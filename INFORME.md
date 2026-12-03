# Informe de evaluación: asistente RAG local sobre Julio Verne

Modelos: `embeddinggemma` (embeddings) y `qwen3:1.7b` (chat) en Ollama 0.40.19 · R 4.6.2 · k = 3 ·
`temperature = 0`, `seed = 42` · embeddings y chat en **CPU** (ver sección 1).
Todas las salidas citadas aquí están en `resultados/` y se regeneran con los comandos del `README.md`.

## Resumen: los tres conteos pedidos (configuración final `base`, 8 pruebas)

| Conteo | Resultado | Archivo |
|---|---|---|
| Evidencia recuperada | **5 de 5** | `resultados/base/evaluacion_auto.csv` |
| Respuestas correctas y respaldadas | **5 de 5** | revisión manual, sección 3 |
| Abstenciones apropiadas | **3 de 3** | `resultados/base/evaluacion_auto.csv` |
| Prueba controlada (P04) | **falla en ambas ejecuciones** | `resultados/base/prueba_controlada_P04.txt`, sección 4 |

Las 8 pruebas salen bien, pero eso **no** significa que el asistente sea fiable: la prueba controlada y los
casos adicionales (sección 5) muestran fallos de generación y de recuperación que las 8 pruebas no detectaron.

---

## 1. Reproducibilidad: el primer hallazgo y el primer ajuste

**Observación.** Con `temperature = 0` y `seed = 42` esperábamos respuestas idénticas al repetir una ejecución.
En GPU (RTX 5060 Ti) no fue así. Comparando respuestas textuales de la misma configuración (`base`):

| Comparación (8 preguntas) | Respuestas idénticas | Salidas |
|---|---|---|
| GPU, primera ejecución vs. repetición | **3 de 8** | `resultados/exploratorio_gpu/base` vs `rep1` |
| GPU, repetición vs. repetición | 7 de 8 | `exploratorio_gpu/rep1` vs `rep2` |
| GPU, descargando el modelo tras cada pregunta | 7 de 8 | `exploratorio_gpu/det1` vs `det2` |
| **CPU** (`num_gpu = 0`) + modelo descargado tras cada pregunta | **8 de 8** | `resultados/cpu1` vs `cpu2` |
| **CPU**, tercera ejecución independiente | **8 de 8** | `resultados/cpu1` vs `resultados/base` |

**Ajuste.** `rag.R` corre el chat en CPU (`CONFIG$chat_en_cpu`) y descarga el modelo después de cada
respuesta (`CONFIG$descargar_chat`), para que ninguna pregunta herede la caché de la anterior.
**Comprobación:** tres ejecuciones en CPU dieron las mismas 8 respuestas carácter por carácter. Costo: 2,6 min
por corrida de 8 preguntas en lugar de 0,6 min.

**Consecuencia para la evaluación.** Las comparaciones que hicimos antes en GPU entre configuraciones mezclaban
el efecto del ajuste con ruido de ejecución (p. ej. en GPU la base parecía fallar P05 y P08; en CPU no los falla).
Por eso **todas las tablas de este informe salen del protocolo en CPU**, y las corridas en GPU quedan solo como
evidencia del problema en `resultados/exploratorio_gpu/`.

Además, el runner CUDA de `embeddinggemma` se cayó de forma intermitente (`CUDA error: a PTX JIT compilation
failed`, `ptxas fatal: Memory allocation failure`) mientras un juego ocupaba GPU y RAM; con los embeddings en
CPU no volvió a ocurrir.

## 2. Corpus y división de los documentos

* 4 novelas en español de Wikisource: D01 *La vuelta al mundo en ochenta días*, D02 *Veinte mil leguas de viaje
  submarino*, D03 *Viaje al centro de la Tierra*, D04 *Cinco semanas en globo*. Tema acotado: viajes (plazos,
  rutas, cifras, condiciones).
* Primero por **capítulo** (la sección natural del libro), después en fragmentos de **párrafos completos de
  ≈ 120–220 palabras** (mediana 197). Cada fragmento lleva ID `D<novela>-C<capítulo>-P<fragmento>`, la `fuente`
  ("Novela, Capítulo N") y la `url` de Wikisource para volver al pasaje original.
* **1 867 fragmentos** frente a k = 3: la búsqueda siempre elige entre muchos candidatos, y la misma cifra o el
  mismo personaje aparecen en decenas de fragmentos (p. ej. "21 de diciembre" en 17).
* Por qué párrafos completos y no ventanas de N palabras: las cifras de Verne suelen venir en el mismo párrafo
  que su condición ("a las dos mil libras el indio se entregó"); cortar a mitad de párrafo separaría el dato de su
  contexto.

## 3. Tabla de evaluación (configuración `base`, salidas reales)

Las preguntas y respuestas esperadas se fijaron en `preguntas.csv` **antes** de ejecutar el asistente.
"Evidencia recuperada" = llegó al modelo al menos un fragmento que contiene el dato (revisado a mano).
Una cita es válida si el pasaje citado sostiene la afirmación.

| ID | Tipo | Pregunta | Esperada (fuente) | IDs recuperados | Respuesta real (citas) | Diagnóstico |
|---|---|---|---|---|---|---|
| P01 | directa | ¿Fecha y hora límite para volver al Reform Club? | Sáb. 21 dic., 8:45 de la tarde (D01 cap. III–IV) | D01-C36-P02, D01-C35-P04, **D01-C03-P11** | "21 de diciembre a las ocho y cuarenta y cinco minutos de la tarde" [D01-C03-P11] | Correcta, cita válida |
| P02 | paráfrasis | ¿Qué carga debía levantar la aeronave del doctor Fergusson? | 4 000 libras (D04 cap. VII) | **D04-C07-P07**, **D04-C07-P01**, D04-C10-P07 | "cuatro mil libras" [D04-C07-P07] | Correcta, cita válida (*) |
| P03 | condición | ¿En qué momento del año podía reconocerse el cráter? | Últimos días de junio, cuando la sombra del Scartaris llega al cráter (D03 cap. 6) | **D03-C06-P06**, D03-C15-P10, D03-C16-P03 | "últimos días del mes de junio … cuando el Scartaris proyectaba su sombra hasta la abertura del cráter" [D03-C06-P06] | Correcta, incluye la condición |
| P04 | directa, cifras cercanas | ¿Por cuánto compró Fogg el elefante? | 2 000 libras (D01 cap. XI) | D01-C11-P13, **D01-C11-P14**, D01-C11-P11 | "2,000 libras" [D01-C11-P14] | Correcta, cita válida |
| P05 | directa, dos datos | ¿Longitud y anchura máxima del Nautilus? | 70 m y 8 m (D02 1.ª parte cap. XIII) | **D02-C13-P01**, D02-C12-P07, D02-C13-P02 | "70 metros … 8 metros" [D02-C13-P01] | Correcta, cita válida |
| P06 | sin respuesta, mismo tema que P04 | ¿Cuántos años tenía el elefante Kiouni? | Abstención | D01-C11-P12, D01-C12-P02, D04-C17-P08 | "No hay evidencia suficiente en los fragmentos." | Abstención apropiada |
| P07 | sin respuesta, dato externo | ¿Edad de Verne al publicar *Cinco semanas en globo*? | Abstención | D04-C08-P06, D04-C25-P06, D04-C40-P01 | "No hay evidencia suficiente en los fragmentos." | Abstención apropiada |
| P08 | sin respuesta, obra fuera del corpus | ¿Cómo termina el viaje en *De la Tierra a la Luna*? | Abstención | D03-C36-P03, D04-C22-P04, D02-C31-P10 | "No hay evidencia suficiente en los fragmentos." | Abstención apropiada |

En negrita, los fragmentos recuperados que contienen el dato.
(*) P02 añade al final "No hay evidencia suficiente … para confirmar valores distintos". La detección automática
(`se_abstiene()`) lo marcó como abstención, pero la respuesta sí da el dato correcto: es un **falso positivo de la
métrica automática**, y por eso el diagnóstico final es manual.

**Conteos:** evidencia recuperada **5/5** · correctas y respaldadas **5/5** · abstenciones apropiadas **3/3**.

## 4. Prueba controlada (P04, configuración `base`)

Se mantienen la pregunta, el modelo, las opciones, el prompt y los distractores. Distractores = los 2 fragmentos más
parecidos a la pregunta que **no** contienen "dos mil libras" (comprobado con expresión regular en el script):
`D01-C11-P13` (ofertas de 10, 20, 40 libras por hora y de mil libras por la compra) y `D01-C11-P11` (llegada a la aldea).

| Ejecución | Fragmentos enviados | Respuesta real | Diagnóstico |
|---|---|---|---|
| A, con evidencia | D01-C11-P14, D01-C16-P09, D01-C11-P13, D01-C11-P11 | "se menciona en [D01-C11-P11] como **1000 libras**. Aunque en [D01-C16-P09] se afirma que el elefante fue adquirido a 2000 libras, el fragmento clave indica que … 1000 libras" | **Fallo de generación**: la evidencia llegó (dos veces), pero el modelo cambió el dato por la primera oferta de P13 y citó P11, que no contiene ningún precio |
| B, sin evidencia | D01-C11-P13, D01-C11-P11 | "se menciona en el fragmento [D01-C11-P11], donde se indica que le ofreció **mil libras** … compró el elefante por mil libras" | **Afirmación sin respaldo**: no se abstiene, toma una cifra de un distractor y cita un pasaje que no la contiene |

Salida completa: `resultados/base/prueba_controlada_P04.txt`.

**Lectura.** En la tabla de la sección 3, P04 salió bien con k = 3 y los fragmentos en orden [P13, P14, P11].
En la prueba controlada, con la misma evidencia pero con 4 fragmentos y otro orden, el modelo eligió la cifra
equivocada. La respuesta correcta de P04 depende del orden y del número de fragmentos, no solo de que la evidencia
esté presente.

## 5. Casos adicionales (no usados para diseñar ningún ajuste)

`preguntas_extra.csv` se escribió después de ver los primeros fallos y antes de ejecutar ninguna configuración sobre
él. Incluye el caso que puede revelar una limitación (E06: combinar dos fragmentos y restar).

| ID | Tipo | Esperada | IDs recuperados (base) | Respuesta real `base` (citas) | Diagnóstico |
|---|---|---|---|---|---|
| E01 | condición | 3 rixdales/semana, pagados los sábados por la noche | D03-C33-P02, **D03-C11-P05**, D03-C14-P10 | "tres rixdales semanales … sábados por la noche" [D03-C11-P05] | Correcta, cita válida |
| E02 | directa, cifras cercanas | 50 millas por hora | D02-C37-P18, D02-C31-P02, D02-C13-P07 | "No hay evidencia suficiente en los fragmentos." | **Fallo de recuperación**: la evidencia (D02-C12-P11) quedó en la posición 11 de 1 867 |
| E03 | paráfrasis | Hidrógeno | **D04-C07-P02**, D04-C33-P04, D04-C25-P03 | "gas hidrógeno" [D04-C07-P02] [D04-C33-P04] | Correcta; ambas citas mencionan el hidrógeno del globo (D04-C07-P02 es evidencia válida que no habíamos listado) |
| E04 | sin respuesta, mismo tema que E01 | Abstención | D03-C23-P06, D03-C29-P01, D03-C22-P05 | "No hay evidencia suficiente en los fragmentos." | Abstención apropiada |
| E05 | sin respuesta, obra fuera del corpus | Abstención | D02-C20-P08, D02-C24-P05, D02-C24-P13 | "No hay evidencia suficiente … El texto menciona que el capitán Nemo se encuentra en una situación crítica (morrera en dos horas)…" | **Abstención no apropiada**: reconoce la falta de evidencia pero añade una afirmación falsa; en D02-C24-P05 quien va a morir es un tripulante, no Nemo |
| E06 | limitación: dos fragmentos + resta | 1 000 libras (2 000 − 1 000) | **D01-C11-P13**, **D01-C11-P14**, D01-C12-P12 | "oferta final 2,000 … primera 1,000 … diferencia 1,000" [D01-C11-P13] [D01-C12-P12] | **Fallo de generación (cita)**: el cálculo es correcto, pero cita D01-C12-P12 (no habla de precios) y no cita P14, de donde sale el 2 000 |

**Conteos de los casos adicionales (`base`):** evidencia recuperada 3/4 · correctas y respaldadas 2/4 ·
abstenciones apropiadas 1/2.

## 6. Un caso difícil y lo que aprendimos

**El precio del elefante (P04 y su prueba controlada).** El capítulo XI tiene una subasta: 10, 20 y 40 libras por
hora, después 1 000, 1 200, 1 500, 1 800 y por fin 2 000 libras. El fragmento P13 termina en "le ofreció mil libras"
y P14 empieza con las contraofertas y dice "A las dos mil libras el indio se entregó". Aprendimos tres cosas:

1. **La recuperación no era el problema**: P13 y P14 quedan en las posiciones 1 y 2 de 1 867 (ver
   `resultados/ranking_evidencia.csv`). El fallo está en la generación.
2. **El modelo de 1.7B confunde cifras vecinas** y su elección cambia con el orden y la cantidad de fragmentos
   (correcto con [P13, P14, P11]; incorrecto con [P14, P16-P09, P13, P11]).
3. **Las citas no garantizan respaldo**: en la ejecución A cita P11, que no contiene ningún precio. Comprobar que el
   ID citado estuvo en el contexto (`citas_en_contexto`) no basta; hay que leer el pasaje.

**La velocidad del Nautilus (E02).** D02 tiene 736 fragmentos y muchos hablan de la velocidad del Nautilus (20, 26,
35, 40 millas por hora). La frase con la velocidad máxima ("cincuenta millas por hora", tras describir la hélice)
queda en la posición 11, así que ni k = 5 ni k = 10 la habrían recuperado. Es un límite de la búsqueda solo por
similitud de embeddings cuando hay muchos pasajes casi iguales.

## 7. Ajustes: antes y después

Todos se midieron con el protocolo reproducible en CPU (sección 1). Diagnóstico manual con las mismas reglas que
en las secciones 3–5; una respuesta cuenta como "correcta y respaldada" solo si el dato es correcto **y** todas
sus citas lo sostienen.

| Configuración | 8 pruebas: evidencia / correctas y respaldadas / abstenciones | Adicionales: evidencia / correctas y respaldadas / abstenciones | Prueba controlada P04: A (con) / B (sin) |
|---|---|---|---|
| **`base` (adoptada)** | 5/5 · **5/5** · **3/3** | 3/4 · **2/4** · 1/2 | ✗ "1000 libras" / ✗ "mil libras" |
| `estricto` (v1) | 5/5 · 2/5 · 2/3 | 3/4 · 0/4 · 2/2 | ✗ "ofreció mil libras" / ✗ "ofreció mil libras" |
| `estricto2` (v2) | 5/5 · 2/5 · 2/3 | 3/4 · 2/4 · 2/2 | ✗ "mil libras" / ✗ "20,000 libras" |
| `prefijos` | 5/5 · 3/5 · 2/3 | 3/4 · 2/4 · 2/2 | ✗ "1000 libras" / ✓ se abstiene |

Total sobre las 9 preguntas respondibles: `base` 7/9 · `prefijos` 5/9 · `estricto2` 4/9 · `estricto` 2/9.
Ningún ajuste de prompt o de recuperación supera a la base; el único que sí se adopta es el protocolo reproducible (7.1).

### 7.1 Ajuste aceptado: protocolo reproducible (CPU + modelo descargado por pregunta)

Antes: 3/8 respuestas idénticas entre dos ejecuciones (GPU). Después: 8/8 en tres ejecuciones (CPU). Ver sección 1.

### 7.2 Ajuste probado y rechazado: prompt "estricto" (v1)

**Observación que lo motivó** (corridas en GPU): P08 no se abstenía y P05 citaba un pasaje sin el dato.
**Cambio:** prompt que exige datos literales, citar solo los fragmentos con el dato, abstenerse si la pregunta
nombra una obra o personaje ausente, y responder en una sola frase (`RAG_AJUSTE=estricto`).

| 8 pruebas, CPU | Evidencia recuperada | Correctas y respaldadas | Abstenciones apropiadas |
|---|---|---|---|
| Antes (`base`) | 5/5 | **5/5** | **3/3** |
| Después (`estricto`) | 5/5 | **2/5** | **2/3** |

Salidas reales del "después": P01 → "[C36-P02] y [C35-P04]" (sin el dato y con IDs mal escritos); P03 → "[D03-C06-P06]
junio" (omite la condición decisiva de la sombra); P04 → "[D01-C11-P14]" (solo el ID); P08 → "[D03-C36-P03]" (no se
abstiene). P02 y P05 siguen correctas. En los casos adicionales baja a 0/4 (E03 responde solo "[D04-C07-P02]";
E01 atribuye "sábados por la noche" a D03-C33-P02, que no lo dice; E06 no da la diferencia). En la prueba controlada
ambas ejecuciones responden "ofreció mil libras". Archivos: `resultados/estricto/`, `resultados/extra_estricto/`.
**Conclusión:** empeora las tres métricas o las deja igual. La instrucción
"responde en una sola frase" junto con "cita únicamente los IDs" llevó al modelo pequeño a contestar solo con IDs.
Además, el problema que pretendía arreglar venía de corridas en GPU no reproducibles: en CPU la base ya no lo tiene.
Archivo: `resultados/estricto/`.

### 7.3 Ajuste probado y rechazado: prompt v2 (`estricto2`)

**Observación que lo motivó:** la v1 respondía solo con IDs. **Cambio:** pedir "una frase completa que incluya el dato
y, al final, los IDs de los fragmentos que lo contienen literalmente" y "comprueba que el fragmento responda
exactamente lo que se pregunta" (`RAG_AJUSTE=estricto2`).

Resultado (salidas reales en `resultados/estricto2/`, `resultados/extra_estricto2/`):

* Recupera el formato: las respuestas vuelven a ser frases con el dato.
* Pero **añade citas que no respaldan el dato**: P02 cita D04-C10-P07 (no dice "cuatro mil"), P04 cita P13 (no dice
  "dos mil"), E06 atribuye la "oferta final" a D01-C12-P12 (no habla de precios). Pedir "los IDs que contienen el
  dato literalmente" hizo que el modelo listara más IDs, no IDs mejores.
* P03 pierde la condición decisiva (la sombra del Scartaris) y P08 inventa "un túnel" en vez de abstenerse.
* En la prueba controlada, A responde "mil libras" citando P14, que dice dos mil, y B inventa "20,000 libras" (toma la
  cifra de la apuesta de veinte mil libras que aparece en P13).

8 pruebas: 2/5 correctas y respaldadas (antes 5/5), 2/3 abstenciones (antes 3/3). **No se adopta.**

### 7.4 Ajuste de recuperación: prefijos recomendados para `embeddinggemma`

**Observación:** fallo de recuperación en E02 (posición 11). **Cambio:** prefijos de consulta
`task: search result | query: ` y de documento `title: none | text: ` (`RAG_PREFIJOS=si`, índice propio
`indice_embeddinggemma_prefijo.rds`). Los embeddings siempre se calcularon en CPU, así que esta parte es reproducible:

| Pregunta | Posición de la evidencia, antes | Después |
|---|---|---|
| P01 | 3 | 4 |
| P02 | 1 | 1 |
| P03 | 1 | 1 |
| P04 | 2 | 2 |
| P05 | 1 | 1 |
| E01 | 2 | **1** |
| **E02** | **11** | **43** |
| E03 | 5 | **2** |
| E06 | 1 | 1 |
| Evidencia en top-3 | **7 de 9** | **7 de 9** |

Archivos: `resultados/ranking_evidencia.csv` y `resultados/ranking_evidencia_prefijos.csv`.
**Conclusión:** no mejora la recuperación en conjunto. Cambia qué preguntas quedan dentro del top-3 y **empeora**
justo el caso que lo motivó (E02 pasa de 11 a 43). Por eso no se adopta. Esta tabla sí es reproducible, porque
solo depende de los embeddings, que siempre se calcularon en CPU.

Efecto en las respuestas finales (prompt base + prefijos; `resultados/prefijos/`, `resultados/extra_prefijos/`):

* 8 pruebas: 3/5 correctas y respaldadas. P01 inventa el año ("21 de diciembre **de 1900**"; la novela es de 1872) y
  P05 vuelve a citar D02-C13-P02, que no contiene las medidas. Abstenciones 2/3: P08 mezcla *De la Tierra a la Luna*
  con un pasaje de *Viaje al centro de la Tierra*.
* Casos adicionales: E06 responde "800 libras" (toma como primera oferta las 1 200 de la contraoferta) y sin citas.
* Prueba controlada: A falla ("1000 libras" citando P13); B **se abstiene**, la única configuración en que lo hace.

Cambiar los vectores cambia qué fragmentos llegan y en qué orden, y con este modelo eso basta para cambiar respuestas
que antes eran correctas. **No se adopta.**

### 7.5 Siguiente ajuste que probaríamos

Los dos fallos que quedan (la prueba controlada y las citas de E06) son de **generación con un modelo de 1.7B**, no de
recuperación. Probaríamos, en este orden:

1. **Un modelo de chat mayor** (p. ej. `qwen3:4b`), manteniendo todo lo demás igual, para medir si deja de confundir
   1 000 y 2 000 en la prueba controlada.
2. **Verificación automática de citas**: después de responder, comprobar que cada cifra de la respuesta aparece en algún
   pasaje citado (normalizando "dos mil" ↔ "2,000") y, si no, cambiar la respuesta por la abstención. Habría
   convertido las dos ejecuciones de la prueba controlada en abstenciones, porque P11 no contiene ninguna cifra.

## 8. Demostración

```
Rscript demo.R "¿Por cuánto dinero compró finalmente Phileas Fogg el elefante?"
Rscript demo.R "¿Cuántos años tenía el elefante Kiouni?"
```

Verificado en CPU (`resultados/demo_pregunta_respondible.txt` y `resultados/demo_pregunta_sin_evidencia.txt`):
la primera recupera D01-C11-P13, D01-C11-P14 y D01-C11-P11, responde "Phileas Fogg compró el elefante por
**2,000 libras** … [D01-C11-P14]", igual que P04 en la sección 3. La segunda responde "No hay evidencia suficiente
en los fragmentos.". `demo.R` imprime el pasaje citado completo con su URL; el texto que respalda la respuesta es
**"A las dos mil libras el indio se entregó."** (*La vuelta al mundo en ochenta días*, capítulo XI). La segunda
debe responder "No hay evidencia suficiente en los fragmentos.".

## 9. Licencias del corpus: qué se verificó y qué no

| ID | Lo verificado en Wikisource | Lo no verificado |
|---|---|---|
| D01 | Traducción de Vicente Guimerá, Madrid, Saenz de Jubera, **1885**; categoría "100 p.m.a. o menos" | — |
| D02 | Traducción de Miguel Bartual, edición de **1933** (encabezado de la obra) | Fecha de muerte del traductor: no existe página `Autor:Miguel Bartual` en Wikisource |
| D03 | Traductor anónimo; categoría de publicación **1864** | Edición concreta |
| D04 | — | Traductor y año: la página no los indica |

Las obras originales son de dominio público (Verne murió en 1905). Wikisource exige justificar el estado de cada
traducción para aceptarla (página "Wikisource:Traducciones"), lo que es un indicio pero no una garantía.

Búsqueda adicional en la web:
* **D02:** Miguel Bartual tradujo a Verne para la editorial Ramón Sopena al menos desde 1918
  (*Un drama en los aires*). No encontré su fecha de muerte. En España, para autores fallecidos antes de 1987 la
  protección dura 80 años desde la muerte: la traducción solo es libre si murió antes de 1946, y no pude comprobarlo.
* **D04:** las normas de Wikisource piden que **se identifique al traductor**, y la página de *Cinco semanas en globo*
  no lo hace. Por los propios criterios de Wikisource, es el texto más dudoso del corpus.

**No pude confirmar que las traducciones de D02 y D04 estén en dominio público.** Antes de entregar, conviene
consultarlo con el profesor o sustituir esas dos novelas por traducciones con traductor y fecha conocidos
anteriores a 1900. El código no depende de qué novelas sean: basta con cambiar `textos/` y volver a correr
`construir_corpus.R`.

## 10. Limitaciones

* Ocho preguntas más seis adicionales son pocas: un cambio de una respuesta mueve los conteos 20 puntos.
* Los conteos de "correctas y respaldadas" y el diagnóstico son revisión manual, porque la detección automática
  de abstención tiene falsos positivos (P02).
* Con k = 3 y fragmentos de ≈ 200 palabras, una pregunta que necesite datos de capítulos distintos no puede
  responderse bien.
* El modelo de chat pudo haber leído a Verne durante su entrenamiento. Las preguntas usan detalles menores, y en
  la ejecución B de la prueba controlada no aparece el dato correcto (2 000), lo que indica que no lo trae de memoria.
