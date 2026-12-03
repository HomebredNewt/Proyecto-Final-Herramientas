# demo.R -- para la demostración en vivo.
# Uso:  Rscript demo.R "¿pregunta?"
# Muestra los pasajes recuperados (ID, fuente, similitud, texto), la respuesta,
# los IDs citados, y abre el texto completo de cada pasaje citado con su URL.

args <- commandArgs(trailingOnly = TRUE)
if (!length(args)) stop("Escriban la pregunta entre comillas.")
source("rag.R", encoding = "UTF-8")

corpus <- cargar_corpus()
indice <- cargar_indice(corpus)
r <- preguntar(paste(args, collapse = " "), corpus, indice)

cat("\nPREGUNTA:", r$pregunta, "\n")
cat("\nPASAJES QUE LLEGARON AL MODELO (k =", K, ")\n")
for (i in seq_len(nrow(r$fragmentos))) {
  f <- r$fragmentos[i, ]
  cat(sprintf("\n[%s] %s  (similitud %.3f)\n%s\n", f$id, f$fuente, f$similitud, f$texto))
}
cat("\nRESPUESTA DEL MODELO:\n", r$respuesta, "\n", sep = "")
cat("\nIDs CITADOS:", if (length(r$citas)) paste(r$citas, collapse = ", ") else "(ninguno)", "\n")
cat("¿Alguna cita fuera del contexto enviado?:",
    if (length(r$citas)) !all(r$citas %in% r$fragmentos$id) else "no hay citas", "\n")
if (se_abstiene(r$respuesta)) cat("El asistente indica que la evidencia es insuficiente.\n")

for (id in r$citas) {
  fila <- corpus[corpus$id == id, ]
  if (nrow(fila)) cat(sprintf("\n--- PASAJE CITADO %s ---\nFuente: %s\nURL: %s\n%s\n",
                              id, fila$fuente, if ("url" %in% names(fila)) fila$url else "(sin url)", fila$texto))
}
