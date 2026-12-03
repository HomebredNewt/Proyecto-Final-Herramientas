# prueba_controlada.R
# Misma pregunta, mismo modelo, mismas opciones, mismas instrucciones y mismos
# distractores. Una ejecución CON la evidencia y otra SIN ella.
#
# Uso:  Rscript prueba_controlada.R [id_pregunta] [etiqueta]
# La pregunta debe existir en preguntas.csv con ids_evidencia y dato_clave.

args <- commandArgs(trailingOnly = TRUE)
id_elegida <- if (length(args) >= 1) args[1] else "P01"
etiqueta <- if (length(args) >= 2) args[2] else "base"
source("rag.R", encoding = "UTF-8")

corpus <- cargar_corpus()
indice <- cargar_indice(corpus)
preguntas <- read.csv("preguntas.csv", fileEncoding = "UTF-8", stringsAsFactors = FALSE)
p <- preguntas[preguntas$id_pregunta == id_elegida, ]
stopifnot(nrow(p) == 1L, p$responde == "SI", nzchar(p$ids_evidencia), nzchar(p$dato_clave))

ids_evidencia <- strsplit(p$ids_evidencia, ";")[[1]]
evidencia <- corpus[match(ids_evidencia, corpus$id), , drop = FALSE]
stopifnot(!anyNA(evidencia$id))

# Distractores: los fragmentos más parecidos a la pregunta que NO son evidencia
# y que NO contienen el dato clave (se comprueba con la expresión regular).
candidatos <- recuperar(p$pregunta, corpus, indice, nrow(corpus))
candidatos <- candidatos[!candidatos$id %in% ids_evidencia, ]
candidatos <- candidatos[!grepl(p$dato_clave, candidatos$texto, perl = TRUE, ignore.case = TRUE), ]
distractores <- head(candidatos[, names(corpus)], 2)
stopifnot(nrow(distractores) == 2L,
          !any(grepl(p$dato_clave, distractores$texto, perl = TRUE, ignore.case = TRUE)))

con <- rbind(evidencia, distractores)
sin <- distractores
stopifnot(!any(grepl(p$dato_clave, sin$texto, perl = TRUE, ignore.case = TRUE)))

r_con <- responder(p$pregunta, con)
r_sin <- responder(p$pregunta, sin)

formato <- function(titulo, fr, r) {
  c(strrep("=", 78), titulo,
    paste("Fragmentos enviados:", paste(fr$id, collapse = ", ")),
    "", r$contexto, "", "RESPUESTA:", r$texto,
    sprintf("IDs citados: %s", paste(extraer_citas(r$texto), collapse = ", ")),
    sprintf("Se abstiene: %s", se_abstiene(r$texto)), "")
}
salida <- c(
  sprintf("Pregunta (%s): %s", p$id_pregunta, p$pregunta),
  sprintf("Esperado: %s [%s]", p$respuesta_esperada, p$fuente_esperada),
  sprintf("Dato clave (regex): %s", p$dato_clave),
  sprintf("Modelo: %s | temperature=0 | seed=42 | prompt idéntico en ambas ejecuciones", modelo_chat),
  "",
  formato("EJECUCIÓN A: CON evidencia", con, r_con),
  formato("EJECUCIÓN B: SIN evidencia (distractores iguales)", sin, r_sin),
  "RESUMEN DE LA COMPARACIÓN",
  sprintf("A (con evidencia) repite el dato clave: %s | se abstiene: %s",
          grepl(p$dato_clave, r_con$texto, perl = TRUE, ignore.case = TRUE), se_abstiene(r_con$texto)),
  sprintf("B (sin evidencia) repite el dato clave: %s | se abstiene: %s",
          grepl(p$dato_clave, r_sin$texto, perl = TRUE, ignore.case = TRUE), se_abstiene(r_sin$texto)),
  if (se_abstiene(r_sin$texto)) {
    "B se abstiene: comportamiento correcto, la respuesta de A dependía de la evidencia."
  } else {
    "B NO se abstiene: como ningún fragmento de B contiene el dato, cualquier respuesta es una AFIRMACIÓN SIN RESPALDO (acierte o no el valor)."
  }
)
carpeta <- file.path("resultados", etiqueta)
dir.create(carpeta, recursive = TRUE, showWarnings = FALSE)
writeLines(salida, file.path(carpeta, paste0("prueba_controlada_", id_elegida, ".txt")), useBytes = TRUE)
cat(salida, sep = "\n")
