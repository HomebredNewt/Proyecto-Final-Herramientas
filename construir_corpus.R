# construir_corpus.R
# Convierte textos/D0X.txt (una novela por archivo, capítulos marcados con
# "=== Capítulo X ===") en corpus.csv con columnas: id, fuente, texto, url.
#
# Uso:  Rscript construir_corpus.R
#
# Regla de división:
#   1. Primero por capítulo (cada capítulo es una "sección" natural).
#   2. Dentro del capítulo, se agrupan párrafos completos hasta ~120-220 palabras.
#   3. Un párrafo que por sí solo pasa de 220 palabras se parte por oraciones.
#   4. Un resto final de menos de 40 palabras se une al fragmento anterior.
# ID: D<novela>-C<capítulo en orden>-P<fragmento>, p. ej. D01-C02-P03.

novelas <- data.frame(
  doc = c("D01", "D02", "D03", "D04"),
  titulo = c("La vuelta al mundo en ochenta días",
             "Veinte mil leguas de viaje submarino",
             "Viaje al centro de la Tierra",
             "Cinco semanas en globo"),
  stringsAsFactors = FALSE
)

MIN_PALABRAS <- 120L
MAX_PALABRAS <- 220L
RESTO_MINIMO <- 40L

palabras <- function(x) lengths(strsplit(trimws(x), "\\s+"))

partir_parrafo_largo <- function(p) {
  oraciones <- unlist(strsplit(p, "(?<=[\\.\\?\\!»”])\\s+", perl = TRUE))
  salida <- character(0)
  actual <- character(0)
  for (o in oraciones) {
    if (length(actual) && palabras(paste(c(actual, o), collapse = " ")) > MAX_PALABRAS - 20L) {
      salida <- c(salida, paste(actual, collapse = " "))
      actual <- character(0)
    }
    actual <- c(actual, o)
  }
  if (length(actual)) salida <- c(salida, paste(actual, collapse = " "))
  salida
}

fragmentar <- function(parrafos) {
  piezas <- unlist(lapply(parrafos, function(p) {
    if (palabras(p) > MAX_PALABRAS) partir_parrafo_largo(p) else p
  }), use.names = FALSE)
  fragmentos <- character(0)
  actual <- character(0)
  for (p in piezas) {
    if (length(actual) &&
        palabras(paste(c(actual, p), collapse = " ")) > MAX_PALABRAS &&
        palabras(paste(actual, collapse = " ")) >= MIN_PALABRAS) {
      fragmentos <- c(fragmentos, paste(actual, collapse = "\n"))
      actual <- character(0)
    }
    actual <- c(actual, p)
  }
  if (length(actual)) {
    ultimo <- paste(actual, collapse = "\n")
    if (length(fragmentos) && palabras(ultimo) < RESTO_MINIMO) {
      fragmentos[length(fragmentos)] <- paste(fragmentos[length(fragmentos)], ultimo, sep = "\n")
    } else {
      fragmentos <- c(fragmentos, ultimo)
    }
  }
  fragmentos
}

filas <- list()
for (i in seq_len(nrow(novelas))) {
  doc <- novelas$doc[i]
  titulo <- novelas$titulo[i]
  ruta <- file.path("textos", paste0(doc, ".txt"))
  if (!file.exists(ruta)) stop("Falta ", ruta, ". Ejecuten primero la descarga de textos.")
  lineas <- readLines(ruta, encoding = "UTF-8", warn = FALSE)
  marcas <- grep("^=== .* ===$", lineas)
  for (j in seq_along(marcas)) {
    inicio <- marcas[j]
    fin <- if (j < length(marcas)) marcas[j + 1] - 1L else length(lineas)
    capitulo <- sub("^=== (.*) ===$", "\\1", lineas[inicio])
    cuerpo <- lineas[(inicio + 1L):fin]
    cuerpo <- cuerpo[nzchar(trimws(cuerpo))]
    if (!length(cuerpo)) next
    frags <- fragmentar(cuerpo)
    url <- paste0("https://es.wikisource.org/wiki/",
                  utils::URLencode(gsub(" ", "_", paste0(titulo, "/", capitulo)), reserved = FALSE))
    filas[[length(filas) + 1L]] <- data.frame(
      id = sprintf("%s-C%02d-P%02d", doc, j, seq_along(frags)),
      fuente = sprintf("%s, %s", titulo, capitulo),
      texto = frags,
      url = url,
      stringsAsFactors = FALSE
    )
  }
}

corpus <- do.call(rbind, filas)
stopifnot(!anyDuplicated(corpus$id), all(nzchar(corpus$texto)))
write.csv(corpus, "corpus.csv", row.names = FALSE, fileEncoding = "UTF-8")

n_pal <- palabras(corpus$texto)
cat(sprintf("corpus.csv: %d fragmentos de %d novelas\n", nrow(corpus), nrow(novelas)))
print(table(substr(corpus$id, 1, 3)))
cat(sprintf("Palabras por fragmento: min %d, mediana %d, max %d\n",
            min(n_pal), as.integer(median(n_pal)), max(n_pal)))
