# Asistente RAG local sobre cuatro novelas de Julio Verne (R + Ollama)

Responde preguntas sobre un corpus de 4 novelas en español, **muestra qué pasajes llegaron al modelo,
qué respondió y qué IDs citó**, y dice "No hay evidencia suficiente en los fragmentos." cuando el dato no está.
Todo corre en la computadora local: no se envía nada a servicios externos.

## Qué incluye

| Archivo / carpeta | Contenido |
|---|---|
| `corpus.csv` | 1 867 fragmentos con columnas `id`, `fuente`, `texto`, `url` |
| `textos/D01..D04.txt` | Texto de cada novela, un capítulo por sección (`=== Capítulo X ===`) |
| `construir_corpus.R` | Divide `textos/` en fragmentos con ID único y genera `corpus.csv` |
| `rag.R` | Funciones: embeddings, similitud coseno, recuperación, respuesta, extracción de citas |
| `preguntas.csv` | Las 8 pruebas (5 respondibles + 3 sin respuesta), definidas **antes** de ejecutar |
| `ejecutar_pruebas.R` | Corre las 8 preguntas y guarda salidas reales |
| `prueba_controlada.R` | Misma pregunta con y sin la evidencia |
| `demo.R` | Una pregunta suelta para la demostración en vivo |
| `preguntas_extra.csv` | Casos adicionales, no usados para diseñar el ajuste |
| `analisis_recuperacion.R` | Posición de la evidencia en el ranking completo de cada pregunta |
| `resultados/` | Salidas reales de cada ejecución (ver abajo) |
| `INFORME.md` | Tabla de evaluación, diagnóstico, reflexión técnica y antes/después |

## Etiquetas exactas de los modelos

```
ollama pull embeddinggemma      # modelo de embeddings  (etiqueta: embeddinggemma:latest)
ollama pull qwen3:1.7b          # modelo de chat        (etiqueta: qwen3:1.7b)
ollama list                     # deben aparecer ambos
```

Versión de Ollama usada: 0.40.19 · R 4.6.2 · httr2 1.3.0 · jsonlite 2.0.0.

## Instrucciones de ejecución

1. **Abrir Ollama** en la misma computadora donde se ejecuta el código (escucha en `http://127.0.0.1:11434`).
2. **Instalar paquetes de R** una sola vez. Hacen falta **dos**: `httr2` no instala `jsonlite` por sí solo
   y sin él falla con `The package "jsonlite" is required`.
   ```r
   install.packages(c("httr2", "jsonlite"))
   ```
3. Abrir una terminal en la carpeta del proyecto. En Windows, si `Rscript` no está en el PATH, usar la ruta
   completa, p. ej. `& "C:\Program Files\R\R-4.6.2\bin\Rscript.exe"`.
4. (Opcional) Regenerar el corpus a partir de `textos/`:
   ```
   Rscript construir_corpus.R
   ```
5. Correr las 8 pruebas. La primera vez construye el índice de embeddings (≈ 4-6 min en CPU) y lo guarda en
   `indice_embeddinggemma.rds`; después se reutiliza. Las 8 preguntas tardan ≈ 2,6 min (chat en CPU).
   ```
   Rscript ejecutar_pruebas.R base
   ```
6. Prueba controlada (pregunta P04, con y sin evidencia):
   ```
   Rscript prueba_controlada.R P04 base
   ```
7. Demostración: una pregunta con respuesta y otra sin ella.
   ```
   Rscript demo.R "¿Por cuánto dinero compró finalmente Phileas Fogg el elefante?"
   Rscript demo.R "¿Cuántos años tenía el elefante Kiouni?"
   ```
   `demo.R` imprime los pasajes recuperados con ID, fuente y similitud, la respuesta, los IDs citados y el
   texto completo (con URL de Wikisource) de cada pasaje citado, para señalar la frase que respalda la respuesta.

### Reproducir el ajuste (antes / después)

Los ajustes probados (ver `INFORME.md`, sección 7) se activan con variables de entorno, sin tocar el código.
La configuración entregada es `base`; las demás se documentan como "antes / después" rechazados.

```powershell
$env:RAG_AJUSTE = "estricto2"          # prompt: base (por omisión), estricto, estricto2
Rscript ejecutar_pruebas.R estricto2
Rscript ejecutar_pruebas.R extra_estricto2 preguntas_extra.csv
Rscript prueba_controlada.R P04 estricto2
Remove-Item Env:RAG_AJUSTE

$env:RAG_PREFIJOS = "si"               # prefijos de embeddinggemma (construye otro índice, ≈ 5 min en CPU)
Rscript ejecutar_pruebas.R prefijos
Rscript analisis_recuperacion.R
Remove-Item Env:RAG_PREFIJOS
```

### Reproducibilidad: por qué todo corre en CPU por defecto

Con `temperature = 0` y `seed = 42` se esperaba obtener siempre la misma respuesta, pero **en GPU no fue así**
(RTX 5060 Ti, Ollama 0.40.19): al repetir la misma configuración, **5 de 8 respuestas cambiaron** entre la primera
y la segunda ejecución, y aun descargando el modelo tras cada pregunta una de 8 seguía cambiando. Las salidas
de esas corridas están en `resultados/exploratorio_gpu/`. En CPU, dos repeticiones dieron **8 de 8 respuestas idénticas**
(`resultados/cpu1` y `resultados/cpu2`), así que `rag.R` usa por defecto:

* `CONFIG$embeddings_en_cpu = TRUE` (embeddings en CPU; además evita fallos de CUDA, ver abajo),
* `CONFIG$chat_en_cpu = TRUE` (variable de entorno `RAG_CHAT_CPU`, por omisión `si`),
* `CONFIG$descargar_chat = TRUE` (el modelo de chat se descarga tras cada respuesta, sin reutilizar caché).

Costo: 8 preguntas tardan ≈ 2,6 min en CPU frente a ≈ 0,6 min en GPU. Para ir más rápido en una demostración
pueden usar `$env:RAG_CHAT_CPU = "no"`, sabiendo que **las respuestas límite pueden variar** de una ejecución a otra.

También en el equipo de desarrollo el runner CUDA de `embeddinggemma` falló de forma intermitente
(`CUDA error: a PTX JIT compilation failed`, `ptxas fatal: Memory allocation failure`) mientras otro programa
(un juego) ocupaba GPU y RAM. Cierren programas pesados mientras se ejecutan las pruebas. `ollama()` además
reintenta solo ante respuestas 500/503 mientras Ollama carga un modelo.

## Cómo se dividieron los documentos

* **Unidad natural = capítulo.** Cada novela se descargó capítulo por capítulo y cada fragmento conserva el
  capítulo de origen en `fuente` (p. ej. *La vuelta al mundo en ochenta días, Capítulo XI*) y su `url`.
* **Fragmentos de ≈ 120–220 palabras** hechos con párrafos completos (mediana 197 palabras, máximo 322).
  Un párrafo que por sí solo pasa de 220 palabras se parte por oraciones; un resto final de menos de 40
  palabras se une al fragmento anterior.
* **ID** = `D<novela>-C<capítulo>-P<fragmento>`, p. ej. `D01-C11-P14` = novela 1, capítulo 11, fragmento 14.
  Para volver al pasaje original basta abrir la `url` del capítulo.
* Resultado: **1 867 fragmentos** (D01 347 · D02 736 · D03 378 · D04 406), muchos más que k = 3, así que la
  búsqueda siempre tiene que elegir entre candidatos.

## Fuentes y licencia del corpus

Las obras originales de Verne (m. 1905) son de dominio público. Los textos son las traducciones al español de
**Wikisource en español** (`es.wikisource.org`), descargadas con la API pública, un capítulo por página:

| ID | Novela | Traducción según Wikisource | Etiqueta de licencia en la página de Wikisource |
|---|---|---|---|
| D01 | La vuelta al mundo en ochenta días | Vicente Guimerá (1885), ortografía de la época | `ES-L`, "100 p.m.a. o menos" |
| D02 | Veinte mil leguas de viaje submarino | Miguel Bartual | `ES-V` |
| D03 | Viaje al centro de la Tierra | autor anónimo (edición de 1864) | `ES-V` |
| D04 | Cinco semanas en globo | **no indicada** en la página | `ES-C` |

Datos adicionales verificados: D02 es la edición de **1933** de Miguel Bartual (sin fecha de muerte del traductor en
Wikisource), D03 figura como publicada en **1864** y D04 no indica traductor ni año. Wikisource advierte que *las
traducciones de Verne pueden no estar en dominio público aunque la obra original sí lo esté*. **No pude confirmar
el estado legal de las traducciones de D02 y D04** (detalle en `INFORME.md`, sección 9). Antes de compartir el corpus
con el profesor, revisen la licencia de cada página (columna `url` de `corpus.csv`) o sustituyan esas novelas por
traducciones publicadas antes de 1900.
`De la Tierra a la Luna` no tiene página en español en Wikisource, por eso se sustituyó por *Cinco semanas en globo*.
