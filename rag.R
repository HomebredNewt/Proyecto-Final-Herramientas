# rag.R -- funciones del asistente RAG local (Ollama + R)
# Se carga con source("rag.R") desde ejecutar_pruebas.R, prueba_controlada.R y demo.R.
# Requiere: Ollama abierto, modelos descargados y el paquete httr2.

base <- Sys.getenv("OLLAMA_URL", "http://127.0.0.1:11434")
modelo_chat <- "qwen3:1.7b"
modelo_embedding <- "embeddinggemma"
K <- 3L                                   # fragmentos que llegan al modelo
ARCHIVO_CORPUS <- "corpus.csv"
FRASE_ABSTENCION <- "No hay evidencia suficiente en los fragmentos."

# Ajustes que se pueden cambiar sin tocar las funciones (ver INFORME.md, sección 7).
CONFIG <- list(
  prefijo_consulta = "",                  # embeddinggemma recomienda "task: search result | query: "
  prefijo_documento = "",                 # y "title: none | text: " para los documentos
  prompt_sistema = paste0(
    "Usa solo los fragmentos. Cita los IDs entre corchetes. ",
    "Si falta evidencia, responde: ", FRASE_ABSTENCION),
  pensar = NULL,                          # NULL = comportamiento por defecto de Ollama
  # TRUE = los embeddings se calculan en CPU (num_gpu = 0). En la máquina donde se
  # desarrolló (RTX 5060 Ti) el runner CUDA de embeddinggemma fallaba de forma
  # intermitente con "PTX JIT compilation failed". Si su GPU no da problemas,
  # pueden poner FALSE (más rápido, mismos resultados salvo diferencias de ~1e-3).
  embeddings_en_cpu = TRUE,
  descargar_chat = TRUE,                  # ver comentario en responder()
  # TRUE = el modelo de chat también corre en CPU (num_gpu = 0). Más lento, pero en las pruebas
  # fue la única forma de obtener respuestas idénticas entre ejecuciones (ver INFORME.md, sección 1).
  chat_en_cpu = Sys.getenv("RAG_CHAT_CPU", "si") == "si"
)

# Ajuste probado en INFORME.md (sección 7). Se activa con la variable de entorno
# RAG_AJUSTE=estricto o estricto2; sin ella se usa el prompt del código base ("base").
AJUSTE <- Sys.getenv("RAG_AJUSTE", "base")
if (AJUSTE == "estricto") {
  CONFIG$prompt_sistema <- paste(
    "Responde solo con datos que aparezcan literalmente en los fragmentos.",
    "Cita únicamente los IDs entre corchetes de los fragmentos que contienen ese dato.",
    "Si la pregunta menciona una obra, un personaje o un dato que no aparece en los fragmentos,",
    "o si ningún fragmento contiene el dato exacto, responde exactamente:", FRASE_ABSTENCION,
    "No uses conocimiento externo ni respondas con un dato aproximado. Responde en una sola frase.")
}

# Ajuste de recuperación: prefijos que recomienda la documentación de embeddinggemma
# (uno para la consulta y otro para los documentos). Se activa con RAG_PREFIJOS=si.
PREFIJOS <- Sys.getenv("RAG_PREFIJOS", "no")
if (PREFIJOS == "si") {
  CONFIG$prefijo_consulta <- "task: search result | query: "
  CONFIG$prefijo_documento <- "title: none | text: "
}

# Ajuste v2: mantiene la exigencia de "estricto" pero pide una frase con el dato
# (la v1 hacía que el modelo respondiera solo con el ID entre corchetes).
if (AJUSTE == "estricto2") {
  CONFIG$prompt_sistema <- paste(
    "Responde en una frase completa que incluya el dato pedido y, al final, los IDs entre corchetes",
    "de los fragmentos que contienen ese dato literalmente.",
    "Comprueba que el fragmento responda exactamente lo que se pregunta, no algo parecido.",
    "Si la pregunta menciona una obra, un personaje o un dato que no aparece en los fragmentos,",
    "o si ningún fragmento contiene el dato exacto, responde exactamente:", FRASE_ABSTENCION,
    "No uses conocimiento externo.")
}

ollama <- function(ruta, datos = NULL) {
  req <- httr2::request(paste0(base, ruta))
  req <- httr2::req_timeout(req, 600)
  # Ollama puede responder 500/503 mientras carga un modelo en memoria: se reintenta.
  req <- httr2::req_retry(req, max_tries = 5, backoff = function(i) 3 * i,
    is_transient = function(resp) httr2::resp_status(resp) %in% c(429L, 500L, 502L, 503L))
  if (!is.null(datos)) req <- httr2::req_body_json(req, datos)
  httr2::resp_body_json(httr2::req_perform(req), simplifyVector = TRUE)
}

cargar_corpus <- function(ruta = ARCHIVO_CORPUS) {
  corpus <- read.csv(ruta, fileEncoding = "UTF-8", stringsAsFactors = FALSE)
  stopifnot(nrow(corpus) > 0, !anyDuplicated(corpus$id),
            all(c("id", "fuente", "texto") %in% names(corpus)))
  corpus
}

embeddings <- function(textos, lote = 16L) {
  grupos <- split(textos, ceiling(seq_along(textos) / lote))
  matrices <- lapply(seq_along(grupos), function(i) {
    if (length(grupos) > 1 && i %% 10 == 1) message(sprintf("  embeddings: lote %d de %d", i, length(grupos)))
    cuerpo <- list(model = modelo_embedding, input = as.list(grupos[[i]]), keep_alive = "30m")
    if (isTRUE(CONFIG$embeddings_en_cpu)) cuerpo$options <- list(num_gpu = 0L)
    salida <- ollama("/api/embed", cuerpo)
    as.matrix(salida$embeddings)
  })
  do.call(rbind, matrices)
}

# El índice se guarda en disco y se reconstruye solo si cambia el corpus,
# el modelo de embeddings o el prefijo de documento.
cargar_indice <- function(corpus, ruta_corpus = ARCHIVO_CORPUS) {
  huella <- paste(unname(tools::md5sum(ruta_corpus)), modelo_embedding, CONFIG$prefijo_documento)
  archivo <- paste0("indice_", gsub("[^A-Za-z0-9]", "", modelo_embedding),
                    if (nzchar(CONFIG$prefijo_documento)) "_prefijo" else "", ".rds")
  if (file.exists(archivo)) {
    guardado <- readRDS(archivo)
    if (identical(guardado$huella, huella)) return(guardado$indice)
  }
  message("Construyendo índice de embeddings (", nrow(corpus), " fragmentos)...")
  indice <- embeddings(paste0(CONFIG$prefijo_documento, corpus$texto))
  saveRDS(list(huella = huella, indice = indice), archivo)
  indice
}

recuperar <- function(pregunta, corpus, indice, k = K) {
  consulta <- as.numeric(embeddings(paste0(CONFIG$prefijo_consulta, pregunta))[1, ])
  producto <- drop(indice %*% consulta)
  normas <- sqrt(rowSums(indice^2)) * sqrt(sum(consulta^2))
  similitud <- producto / normas
  filas <- head(order(similitud, decreasing = TRUE), k)
  resultado <- corpus[filas, , drop = FALSE]
  resultado$similitud <- similitud[filas]
  resultado
}

armar_contexto <- function(fragmentos) {
  pasajes <- sprintf("[%s] %s\n%s", fragmentos$id, fragmentos$fuente, fragmentos$texto)
  if (length(pasajes)) paste(pasajes, collapse = "\n\n") else "(Sin fragmentos)"
}

responder <- function(pregunta, fragmentos) {
  contexto <- armar_contexto(fragmentos)
  cuerpo <- list(
    model = modelo_chat,
    stream = FALSE,
    options = c(list(temperature = 0, seed = 42L),
                if (isTRUE(CONFIG$chat_en_cpu)) list(num_gpu = 0L)),
    # Reproducibilidad: con TRUE el modelo de chat se descarga tras cada respuesta, así cada
    # pregunta arranca sin la caché de la petición anterior. Sin esto, la misma configuración
    # dio respuestas distintas entre ejecuciones (5 de 8 cambiaron), aun con temperature = 0.
    keep_alive = if (isTRUE(CONFIG$descargar_chat)) 0L else "30m",
    messages = list(
      list(role = "system", content = CONFIG$prompt_sistema),
      list(role = "user", content = paste("Fragmentos", contexto, "Pregunta", pregunta, sep = "\n"))
    )
  )
  if (!is.null(CONFIG$pensar)) cuerpo$think <- CONFIG$pensar
  respuesta <- ollama("/api/chat", cuerpo)
  texto <- respuesta$message$content
  texto <- trimws(gsub("(?s)<think>.*?</think>", "", texto, perl = TRUE))
  list(texto = texto, contexto = contexto)
}

extraer_citas <- function(texto) {
  unique(regmatches(texto, gregexpr("D[0-9]{2}-C[0-9]{2,3}-P[0-9]{2,3}", texto))[[1]])
}

se_abstiene <- function(texto) grepl("No hay evidencia suficiente", texto, fixed = TRUE)

# Ejecuta una pregunta completa y devuelve una lista con todo lo inspeccionable.
preguntar <- function(pregunta, corpus, indice, k = K) {
  fragmentos <- recuperar(pregunta, corpus, indice, k)
  r <- responder(pregunta, fragmentos)
  list(pregunta = pregunta, fragmentos = fragmentos, contexto = r$contexto,
       respuesta = r$texto, citas = extraer_citas(r$texto))
}
