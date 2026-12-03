# analisis_recuperacion.R
# Para cada pregunta respondible: en qué posición del ranking completo (1 a N fragmentos)
# queda cada fragmento de evidencia. Sirve para diagnosticar fallos de recuperación
# y para decidir si subir k es una solución razonable.
#
# Uso:  Rscript analisis_recuperacion.R
# Genera: resultados/ranking_evidencia.csv

source("rag.R", encoding = "UTF-8")
corpus <- cargar_corpus()
indice <- cargar_indice(corpus)

archivos <- c("preguntas.csv", "preguntas_extra.csv")
filas <- list()
for (a in archivos) {
  pr <- read.csv(a, fileEncoding = "UTF-8", stringsAsFactors = FALSE)
  pr <- pr[pr$responde == "SI", ]
  for (i in seq_len(nrow(pr))) {
    ranking <- recuperar(pr$pregunta[i], corpus, indice, nrow(corpus))
    ev <- strsplit(pr$ids_evidencia[i], ";")[[1]]
    pos <- match(ev, ranking$id)
    filas[[length(filas) + 1L]] <- data.frame(
      archivo = a, id_pregunta = pr$id_pregunta[i],
      evidencia = paste(ev, collapse = ";"),
      posiciones = paste(pos, collapse = ";"),
      mejor_posicion = min(pos),
      en_top3 = min(pos) <= 3, en_top5 = min(pos) <= 5, en_top10 = min(pos) <= 10,
      stringsAsFactors = FALSE)
  }
}
res <- do.call(rbind, filas)
dir.create("resultados", showWarnings = FALSE)
write.csv(res, if (PREFIJOS == "si") "resultados/ranking_evidencia_prefijos.csv" else "resultados/ranking_evidencia.csv",
          row.names = FALSE, fileEncoding = "UTF-8")
print(res[, c("id_pregunta", "evidencia", "posiciones", "mejor_posicion")], row.names = FALSE)
cat(sprintf("\nEvidencia en top-3: %d de %d | top-5: %d de %d | top-10: %d de %d\n",
            sum(res$en_top3), nrow(res), sum(res$en_top5), nrow(res), sum(res$en_top10), nrow(res)))
