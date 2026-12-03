# ejecutar_pruebas.R
# Corre las 8 preguntas de preguntas.csv con el asistente y guarda salidas reales.
#
# Uso:  Rscript ejecutar_pruebas.R [etiqueta]
#   etiqueta (opcional): sufijo de la carpeta de resultados, p. ej. "antes" o "despues".
#
# Genera en resultados/<etiqueta>/:
#   evaluacion_auto.csv   una fila por pregunta (IDs recuperados, citas, respuesta, banderas)
#   salidas_completas.txt pasajes enviados al modelo, respuesta y citas de cada pregunta
#   conteos.txt           los tres conteos automáticos (el diagnóstico final lo confirma una persona)

args <- commandArgs(trailingOnly = TRUE)
etiqueta <- if (length(args)) args[1] else "base"
archivo_preguntas <- if (length(args) >= 2) args[2] else "preguntas.csv"   # 2.º argumento opcional: otro CSV (casos adicionales)
source("rag.R", encoding = "UTF-8")

corpus <- cargar_corpus()
indice <- cargar_indice(corpus)
preguntas <- read.csv(archivo_preguntas, fileEncoding = "UTF-8", stringsAsFactors = FALSE)
if (archivo_preguntas == "preguntas.csv") stopifnot(nrow(preguntas) == 8L, sum(preguntas$responde == "SI") == 5L)

carpeta <- file.path("resultados", etiqueta)
dir.create(carpeta, recursive = TRUE, showWarnings = FALSE)

filas <- list()
bitacora <- character(0)
for (i in seq_len(nrow(preguntas))) {
  p <- preguntas[i, ]
  cat(sprintf("[%s] %s\n", p$id_pregunta, p$pregunta))
  r <- preguntar(p$pregunta, corpus, indice)
  esperados <- if (nzchar(p$ids_evidencia)) strsplit(p$ids_evidencia, ";")[[1]] else character(0)
  filas[[i]] <- data.frame(
    id_pregunta = p$id_pregunta,
    tipo = p$tipo,
    responde = p$responde,
    pregunta = p$pregunta,
    respuesta_esperada = p$respuesta_esperada,
    fuente_esperada = p$fuente_esperada,
    ids_evidencia = p$ids_evidencia,
    ids_recuperados = paste(r$fragmentos$id, collapse = ";"),
    similitudes = paste(sprintf("%.3f", r$fragmentos$similitud), collapse = ";"),
    # TRUE si llegó al modelo al menos un fragmento de evidencia (cada uno contiene el dato)
    evidencia_recuperada = if (length(esperados)) any(esperados %in% r$fragmentos$id) else NA,
    respuesta_real = gsub("\\s*\n\\s*", " / ", r$respuesta),
    ids_citados = paste(r$citas, collapse = ";"),
    citas_en_contexto = if (length(r$citas)) all(r$citas %in% r$fragmentos$id) else NA,
    abstencion = se_abstiene(r$respuesta),
    stringsAsFactors = FALSE
  )
  bitacora <- c(bitacora,
    strrep("=", 78),
    sprintf("%s (%s, %s)", p$id_pregunta, p$tipo, if (p$responde == "SI") "respondible" else "sin respuesta"),
    "Pregunta: ", p$pregunta,
    sprintf("Esperado: %s [%s] (evidencia: %s)", p$respuesta_esperada, p$fuente_esperada, p$ids_evidencia),
    "", "PASAJES ENVIADOS AL MODELO:",
    sprintf("  %s  similitud=%.3f", r$fragmentos$id, r$fragmentos$similitud),
    "", r$contexto, "",
    "RESPUESTA REAL:", r$respuesta,
    sprintf("IDs citados: %s", if (length(r$citas)) paste(r$citas, collapse = ", ") else "(ninguno)"),
    "")
}
resultado <- do.call(rbind, filas)
write.csv(resultado, file.path(carpeta, "evaluacion_auto.csv"), row.names = FALSE, fileEncoding = "UTF-8")
writeLines(bitacora, file.path(carpeta, "salidas_completas.txt"), useBytes = TRUE)

resp <- resultado$responde == "SI"
conteos <- c(
  sprintf("Configuración: modelo_chat=%s, modelo_embedding=%s, k=%d, ajuste=%s, prefijos=%s, preguntas=%s",
          modelo_chat, modelo_embedding, K, AJUSTE, PREFIJOS, archivo_preguntas),
  sprintf("Evidencia recuperada (automático): %d de %d", sum(resultado$evidencia_recuperada[resp]), sum(resp)),
  sprintf("Abstenciones (automático): %d de %d", sum(resultado$abstencion[!resp]), sum(!resp)),
  "Respuestas correctas y respaldadas: requiere lectura humana (ver INFORME.md)")
writeLines(conteos, file.path(carpeta, "conteos.txt"), useBytes = TRUE)
cat("\n", paste(conteos, collapse = "\n"), "\n", sep = "")
cat("Salidas guardadas en", carpeta, "\n")
