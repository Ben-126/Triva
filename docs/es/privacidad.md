<!-- Traducción al español de docs/confidentialite.md: la versión francesa es la que prevalece. -->

# Política de privacidad de Triva

*Última actualización: 27 de diciembre de 2026*

*Esta es una traducción. En caso de diferencia, la [versión francesa](../confidentialite.md) prevalece.*

Esta página explica, de forma sencilla, qué hace Triva con tus datos. Está escrita para que la entienda todo el mundo, incluso si estás en el instituto.

## En resumen

- **Triva no tiene servidor.** El editor de Triva no recibe, no ve ni guarda **ninguna** de tus preguntas, respuestas o claves. (Única excepción posible: los informes anónimos de fallos que envía Apple, si lo has aceptado; mira la parte 10.)
- **Sin cuenta, sin publicidad, sin medición de audiencia, sin rastreo.** Triva no tiene ninguna herramienta de estadísticas ni de publicidad.
- **Lo que hagas en Triva se queda en tu dispositivo** (iPhone, iPad o Mac), salvo lo que haya que enviar a Internet para responder a tu pregunta y, si dejas **Handoff** activado, el texto de tu pregunta actual y, si continúas en otro dispositivo, tu conversación (ver más abajo).
- Cuando Triva envía algo por Internet, lo hace **directamente** desde tu dispositivo a un servicio externo (un buscador, una IA que hayas elegido…). Estos servicios ven, como mínimo, la **dirección IP** de tu dispositivo. Cada uno aplica sus propias normas. Todos ellos aparecen enumerados más abajo.
- El **widget**, **Spotlight**, la **actividad en directo**, el **compartir** con Triva, **Siri** y **Atajos** funcionan en tu dispositivo: Triva no envía nada de esto a su editor. Los tres primeros se configuran en **Ajustes > Integraciones**, y en la parte 2 verás exactamente qué datos guardan.
- **Handoff** (reanudar tu conversación en curso en otro de tus dispositivos) está **activado por defecto**: el sistema de Apple te sugerirá el texto de tu pregunta actual en tus dispositivos conectados a la misma cuenta de iCloud; si la retomas en uno de ellos, tu **conversación completa** (tus preguntas, las respuestas y sus fuentes) se envía directamente desde tu dispositivo y se guarda en el historial. Triva no se la envía a su editor. Puedes desactivarlo en **Ajustes > Integraciones** (mira las secciones 2.1 y 3.8). <!-- validé par Ben le 2027-01-01 -->
- El **dictado** (botón del micrófono) y la **lectura en voz alta** de las respuestas se hacen en tu dispositivo. Triva solo activa el micrófono cuando tocas el botón del micrófono o usas el comando «Pregunta por voz», no guarda **ninguna grabación** y el texto dictado aparece en la barra de entrada sin enviarse nunca por sí solo (véase 2.2).
- Puedes borrar en cualquier momento tu historial, tus favoritos, las cachés y lo que Triva haya publicado en el widget, en Spotlight y en la actividad en directo, en **Ajustes > Datos > Borrar todo**; tus claves y los modelos locales se borran en sus propios ajustes (mira la sección 7).

## 1. ¿Quién publica Triva?

Triva la publica **Ben Podrojsky**, a título no profesional.

Contacto para cualquier duda sobre tus datos: **benpodro@gmail.com**.

Triva es gratis, sin anuncios y sin compras integradas.

## 2. Lo que queda en tu dispositivo

Estos datos se guardan **solo en tu dispositivo**. El editor no tiene acceso a ellos.

| Datos | ¿Dónde? | ¿Cuánto tiempo? |
|---|---|---|
| Historial: tus preguntas, las respuestas y las fuentes encontradas | Base de datos local de la app | Hasta que la borres |
| Favoritos | Base de datos local de la app | Hasta que los borres |
| Ajustes (motor de IA elegido, proveedor, modelo, tus instancias de búsqueda, tus consentimientos para las IA en la nube…) | Ajustes de la app (`UserDefaults`) | Hasta que los cambies o elimines la app |
| Tus claves API (IA en la nube, Brave, Tavily, Linkup) | Llavero del dispositivo (el almacén de contraseñas de Apple) | Hasta que las elimines en Ajustes > Claves API o Claves de búsqueda |
| Lista de instancias de búsqueda públicas y su fiabilidad medida | Almacenamiento interno de la app | Actualización a medida que lo vas usando |
| Caché de la pestaña «Descubrir» (artículos recientes). Las respuestas de las IA, de los motores de búsqueda y de las páginas leídas **no** se guardan en una caché en el disco | Almacenamiento interno de la app | Se renueva automáticamente; se vacía con «Borrar todo» |
| Sitios web que has aceptado abrir desde una respuesta (mira 3.5): solo su **nombre de dominio**, ni la dirección completa ni la fecha | Base de datos local de la app | Hasta que pulses «Borrar todo» |
| Modelos de IA locales (MLX) que te has descargado | Almacenamiento interno de la app | Hasta que los elimines en Ajustes > Modelos MLX |
| Archivos que adjuntas a una pregunta (seleccionados en «Archivos», pegados, arrastrados y soltados, tomados de la galería de fotos o recibidos a través de la función de compartir) | El archivo no se envía a ningún otro sitio: su texto se lee en tu dispositivo. Para la vista previa y la función de arrastrar y soltar, Triva guarda una copia temporal del archivo, solo en tu dispositivo. Se borra cuando eliminas el archivo, empiezas una nueva conversación, cierras la ventana o usas «Borrar todo», y, a más tardar, la próxima vez que abras Triva. No se hace copia de más de 200 MB (en ese caso, no habrá vista previa). En el caso de una **imagen**, el texto se lee en tu dispositivo (Vision) y, si Apple Intelligence está activado, la imagen también se describe en tu dispositivo con Apple Intelligence: la imagen en sí nunca se envía, y tanto el texto reconocido como la descripción siguen la misma regla que el texto de un PDF. El **nombre del archivo** y los **fragmentos** que han servido de fuente para la respuesta se guardan junto con ella en el historial (y en los favoritos si la añades allí). | La copia: mira la regla de la izquierda. El nombre y los fragmentos: hasta que borres la conversación o el favorito, o pulses «Borrar todo». |
| Páginas que has hecho que se lean con «Leer esta página» | **Solo en memoria** | Hasta que cierres Triva o pulses «Borrar todo» |
| Datos de las páginas web abiertas en el **navegador integrado** (cookies, datos de las páginas web) | iPhone y iPad: almacenamiento del navegador integrado (Safari), específico de Triva. Mac: **no se guarda nada** | iPhone y iPad: hasta que la web los borre, utilices «Borrar todo» (que también los elimina) o elimines la app |

**Seguridad.** Triva no añade ningún cifrado propio: tus datos están protegidos por la seguridad de tu dispositivo (código o contraseña, cifrado integrado del iPhone y el iPad, FileVault en Mac si está activado). Se incluyen en las **copias de seguridad** de tu dispositivo (iCloud u ordenador), igual que los datos de otras apps. Tres excepciones: la carpeta que Triva comparte con su widget y su extensión para compartir (véase 2.1), que es solo un punto de paso, y los modelos de IA locales, que puedes volver a descargar: Triva le pide al sistema que no los incluya en las copias de seguridad; y la caché de la pestaña «Descubrir», que el sistema no incluye.

### 2.1 Widget, Spotlight, actividad en directo, compartir, Handoff

Estas funciones conectan Triva con el sistema de tu dispositivo. No pasan por ningún servidor del editor. Las tres primeras, y Handoff, tienen un ajuste en **Ajustes > Integraciones**.

| Función | Qué se guarda y dónde | ¿Cuánto tiempo? |
|---|---|---|
| **Última pregunta en el widget** (desactivada por defecto) | Un pequeño archivo en una carpeta compartida entre Triva y su widget (en tu dispositivo): el **título** (80 caracteres como máximo; suele ser un resumen de tu primera pregunta, y si no, su comienzo; mira la fila de Spotlight), el identificador y la fecha de tu **última conversación**, nunca el texto de una respuesta ni varias conversaciones. Mientras el ajuste esté desactivado, este archivo no existe: el widget solo muestra el gesto «Nueva pregunta». El widget lee este archivo, no escribe nada y no usa Internet. Si lo añades a la pantalla de bloqueo, el título se puede leer sin desbloquear el dispositivo, a menos que hayas elegido en iOS ocultar el contenido sensible | Se actualiza cuando cambia tu historial; se borra al instante cuando desactivas el ajuste o usas «Borrar todo». |
| **Historial en Spotlight** (activado por defecto) | El **título** y la **fecha** de tus 500 conversaciones más recientes, en el índice de Spotlight de tu dispositivo, que se queda en el dispositivo. El título de una conversación suele resumir tu primera pregunta (60 caracteres como máximo); lo escribe Apple Intelligence o, si no la tienes, el motor de IA que hayas elegido (parte 3.3). Si ninguno puede escribirlo, es el comienzo de tu pregunta. En ambos casos, dice de qué trata tu pregunta. Nunca el resto del texto de las preguntas ni de las respuestas. Triva también guarda en sus ajustes los identificadores de lo que ha indexado (sin los títulos), para poder eliminarlo | Se elimina cuando borras la conversación, desactivas el ajuste o usas «Borrar todo». |
| **Actividad en directo durante una búsqueda** (activada por defecto; iPhone y iPad) | Durante una búsqueda, la etapa («Reflexión…», «Buscando fuentes…», «Lectura de 3 fuentes», «Redactando…», «Respuesta lista») y el número de fuentes, tanto en la pantalla bloqueada como en la Dynamic Island. Nunca el contenido del razonamiento del modelo: solo el nombre de la etapa. Con **Mostrar la pregunta** (activado por defecto, ajuste que se encuentra en «Actividad en directo»), tu **pregunta** también aparece ahí (una línea, 140 caracteres como máximo); si está desactivado, no se envía ningún rastro de tu pregunta a la actividad, y la que esté en curso la pierde al instante. La actividad solo se inicia si Triva está abierta, se actualiza desde el dispositivo sin necesidad de un servidor ni notificaciones push, y también puede mostrarse, según tus dispositivos, en un reloj, un Mac o CarPlay asociados. Tu pregunta, cuando aparece ahí, se puede leer sin desbloquear el dispositivo, a menos que hayas elegido en iOS ocultar el contenido sensible | Respuesta lista y Triva abierta: desaparece al instante. Respuesta lista y Triva en segundo plano: como máximo 30 minutos. Búsqueda interrumpida o fallida: como máximo 5 minutos. También se retira cuando desactivas el ajuste (si solo desactivas «Mostrar la pregunta», se retira la pregunta pero se mantiene el paso), borras la conversación, usas «Borrar todo» o la próxima vez que abras Triva. |
| **Compartir con Triva** («Buscar con Triva» en la hoja de compartir; iPhone y iPad) | Lo que compartes (un texto, una dirección de página con su título, un PDF, un documento Word .docx o una imagen) se deposita en una carpeta compartida entre la extensión de compartir y Triva, en tu dispositivo: un máximo de 10 compartidos (más allá, los más antiguos se borran y Triva te lo dice), 400 MB de archivos (PDF o Word hasta 200 MB, imagen hasta 50 MB). El texto está limitado a 2.000 caracteres y el nombre del archivo se limpia. La extensión no envía nada a Internet ni inicia ninguna búsqueda. En la próxima vez que Triva pase al primer plano, se recuperan todos los compartidos en espera, en el orden: los textos llegan después en la barra de entrada (nunca enviados sin ti) y los archivos se adjuntan a la pregunta, dentro del límite de archivos de una conversación (copia temporal, ver más arriba). | Se borra de la carpeta compartida en cuanto Triva lo recupere; si no, caduca al cabo de 24 horas y se borra la próxima vez que Triva o la extensión se ejecuten; o bien con «Borrar todo». La carpeta de trabajo de la extensión (carpeta temporal) se borra al finalizar el uso compartido o, a más tardar, en el siguiente uso compartido. |
| **Handoff: continuar en otro dispositivo** («Continuar en mis otros dispositivos», activado por defecto; iPhone, iPad y Mac) | **Dos cosas.** Primero, el **anuncio**: el texto de tu pregunta actual (el de la barra de entrada o, si no hay ninguna, tu última pregunta; 1.200 caracteres como máximo) y el identificador de tu conversación. Triva se los envía al sistema, que los muestra en tus **otros dispositivos conectados a la misma cuenta de iCloud** (función Continuidad de Apple). Después, **solo si continúas en el otro dispositivo**, este solicita tu **conversación completa** al dispositivo desde el que vienes, que se la envía directamente: tus preguntas y las respuestas ya completadas, con sus fuentes (títulos, direcciones y extractos), hasta un máximo de 200 mensajes y 2 MB (los más antiguos se descartan si se supera el límite); una respuesta que aún esté en curso no se envía. El otro dispositivo la guarda en su historial, donde permanece como el resto de tus conversaciones. Nunca: los archivos adjuntos (solo su nombre y los extractos que sirvieron de fuentes forman parte de las fuentes enviadas), tus claves, el motor elegido ni tus ajustes. Triva no le pone ningún nombre a esta actividad y no la incluye ni en Spotlight ni en las sugerencias de Siri. No se envía nada al editor. El transporte lo gestiona Apple: según su guía de seguridad, el anuncio se cifra con claves guardadas en el Llavero de tus dispositivos y se protege igual que un iMessage; se envía por Bluetooth o, en algunos casos, a través del servicio de notificaciones de Apple; para contenidos más pesados, la guía describe una conexión Wi-Fi directa entre los dos dispositivos, cifrada (véase 3.8). En el otro dispositivo, no pasa nada sin ti: tú decides continuar, se abre la conversación, el texto que habías escrito aparece en la barra de entrada justo después de lo que ya hay ahí, y nunca se envía nada sin ti. Si la conversación no aparece, solo se recupera el texto de tu pregunta y Triva te lo indica | Siempre y cuando la ventana activa de Triva contenga una conversación o este texto y la opción esté activada. No se te sugerirá ni mostrará nada más cuando desactives la opción (aunque el otro dispositivo la solicite después), ni cuando borres la conversación. «Borrar todo» no vacía la barra de entrada: cualquier texto que quede ahí seguirá apareciendo. Lo que ya haya recibido otro dispositivo es una copia en su historial: allí se borra como cualquier conversación, y al pulsar «Borrar todo» en el otro dispositivo también se borra. Cuánto tiempo el sistema de Apple sigue mostrando el anuncio en tus otros dispositivos: eso lo decide él, no Triva |

En Mac, no hay extensión para compartir ni actividad en directo (Handoff, en cambio, sí funciona en Mac). La carpeta compartida con el widget solo se usa si alguna vez has activado «Última pregunta en el widget».

**Siri y Atajos.** Las acciones de Triva («Hacer una pregunta a Triva», «Nueva búsqueda», «Buscar en el historial», «Abrir una conversación», «Elegir el modo de respuesta») no guardan nada más de lo que se describe aquí. Una pregunta que hagas a través de Siri o Atajos se guarda en tu historial igual que las demás. Las conversaciones que ven Siri y Atajos se reducen a su título y fecha; «Buscar en el historial» también encuentra texto de tus mensajes, pero solo muestra títulos y fechas, y te pide que desbloquees el dispositivo. Consulta también la sección 3.7.

**Pegar y galería de fotos.** Al pegar un archivo o una imagen (⌘V en Mac, «Pegar» en el menú del clip en iPhone y iPad), solo se lee el portapapeles en el momento en que lo solicitas. En el caso de una foto, Triva no tiene acceso a tu galería: se abre el selector de fotos del sistema, y Triva solo recibe las fotos que elijas allí. Un archivo pegado o una foto siguen entonces la misma regla que cualquier archivo adjunto (línea «Archivos que adjuntas» más arriba).

### 2.2 Dictado y lectura en voz alta

Estas dos funciones se basan en las herramientas de voz integradas en tu dispositivo. No pasan por ningún servidor del editor.

| Función | Qué pasa y dónde | ¿Cuánto tiempo? |
|---|---|---|
| **Dictado** (botón del micrófono de la barra de entrada o comando «Pregunta por voz»; iPhone, iPad y Mac) | Triva solo abre el **micrófono** cuando tocas el botón del micrófono o activas el comando «Pregunta por voz» (botón de Acción, Centro de control, Siri o Atajos). Tu voz se convierte en texto **en tu dispositivo** gracias al reconocimiento de voz de Apple integrado en el sistema. Triva no guarda **ninguna grabación**: no guarda ningún archivo de audio, y solo el texto reconocido aparece en la barra de entrada. Después decides si lo envías o no: **nada se envía nunca por sí solo** tras un dictado. El micrófono se apaga cuando tocas «Detener el dictado», tras un breve silencio, al cabo de un minuto más o menos, o, en el iPhone y el iPad, cuando Triva pasa a segundo plano. | No se guarda ningún sonido. El texto reconocido se queda en la barra de entrada como si lo hubieras escrito tú (por lo que, al igual que este, puede aparecer como sugerencia en Handoff; ver 2.1) |
| **Lectura en voz alta** (botón «Escuchar la respuesta» debajo de cada respuesta completada; opción «Leer las respuestas a las preguntas dictadas» en **Ajustes > Voz**, desactivada por defecto) | El texto de la respuesta lo lee el sintetizador de voz de Apple integrado en el sistema, con la voz que hayas elegido en los ajustes de tu dispositivo, **sin enviar nada**: Triva no graba la voz sintética ni la comparte. El ajuste se guarda en los ajustes de la app (`UserDefaults`) | Mientras dure la reproducción; se detiene cuando la detienes, cuando cambia la conversación o se borra, o cuando abres el micrófono. |

**Permisos.** Triva te pide permiso para usar el **micrófono** la primera vez que toques el botón del micrófono, nunca al iniciar la app. Dependiendo de tu dispositivo, el sistema también puede pedirte permiso para el «**reconocimiento de voz**». Si rechazas cualquiera de ellos, solo no podrás usar el dictado: el resto de Triva funciona como antes. Puedes retirarlos o volver a concederlos en cualquier momento, en los ajustes de tu dispositivo (iPhone y iPad: Ajustes > Triva; Mac: Ajustes del Sistema > Privacidad y seguridad). La lectura en voz alta no necesita ningún permiso.

**El modelo de reconocimiento.** La primera vez que dictes, es posible que tu dispositivo tenga que descargar de Apple el modelo de reconocimiento de voz de tu idioma. Esta descarga la realiza el sistema, sin incluir nada de lo que digas (véase 3.9). El dictado se realiza en el idioma de tu dispositivo.

Una pregunta dictada y enviada sigue exactamente el mismo proceso que una pregunta escrita (apartados 3.2 y 3.3), con el motor de IA que hayas elegido. <!-- validé par Ben le 2027-01-01 ; «sur l'appareil» confirmé par l'essai en mode Avion de Ben le 2026-12-02 -->

## 3. Lo que se envía por Internet y a quién

Todos estos envíos salen **directamente de tu dispositivo**. Ninguno pasa por un servidor del editor. Cada servicio recibe, como mínimo, la dirección IP de tu dispositivo y la hora de la solicitud.

### 3.1 Automáticamente, sin que tengas que hacer nada

| A quién | Cuándo | Lo que se envía |
|---|---|---|
| **searx.space** (directorio de instancias públicas de SearXNG) | Cuando abras Triva, como máximo una vez cada 24 horas (una hora después de un intento fallido de conexión) | Nada más que la solicitud de la lista |
| **Algunas instancias públicas de SearXNG** | Cuando se haya descargado la lista (para comprobar las nuevas instancias) y cada vez que abras Triva para volver a probar como máximo 3 instancias que no funcionaban bien | Una búsqueda de prueba, siempre con la palabra «test». **Ninguna de tus preguntas.** |

Puedes desactivar estas comprobaciones con la opción **«Actualizar la lista automáticamente»** (Ajustes > Avanzado).

### 3.2 Cuando haces una pregunta

| A quién | Cuándo | Lo que se envía |
|---|---|---|
| **Instancias de SearXNG** (públicas o las que hayas añadido) | Cada vez que busques algo | Tu pregunta (a veces reformulada), el idioma, el tipo de búsqueda, la página de resultados, el periodo; filtro para adultos «moderado» por defecto, que se puede desactivar en Ajustes > Avanzado |
| **Fuentes abiertas**: Wikipedia, OpenAlex, arXiv, Marginalia Search | Búsqueda, cuando son útiles | Las palabras de tu búsqueda |
| **Brave Search**, **Tavily** o **Linkup** | Solo si has introducido tu propia clave | Las palabras de tu búsqueda y tu clave |
| **Las páginas web encontradas** (cualquier sitio web) | Para leer las fuentes de la respuesta | Una solicitud de la página, con un nombre que identifica a Triva. Para esta lectura automática, Triva respeta los sitios que la rechazan (archivo `robots.txt`, o señales «noai» y «tdm-reservation» enviadas por la página). Si pulsas **«Leer esta página»** en una fuente rechazada, Triva la lee por ti, como un navegador, sin aplicar ese rechazo. |
| **Open-Meteo** (el tiempo) | Cuando tu pregunta sea sobre el tiempo | El nombre de la ciudad que has escrito y, a continuación, sus coordenadas |
| **Servidores de imágenes y miniaturas, YouTube** | Cuando aparecen resultados de imágenes o vídeos | La solicitud de la imagen (como en un navegador) |

Triva solo guarda en tu historial el **título y el enlace** de los resultados de Brave y Linkup, debido a las condiciones de estos dos servicios.

### 3.3 El motor de IA que escribe la respuesta

Tú mismo eliges el motor en Ajustes.

- **Apple Intelligence, en el dispositivo** y **Modelo local (MLX)**: la respuesta se genera en tu dispositivo. No se envía nada a una IA externa.
- Triva no usa hoy la **nube privada de Apple** (Private Cloud Compute): con Apple Intelligence, todo se hace en tu dispositivo.
- **Clave API personal** (IA en la nube): Triva envía al proveedor que hayas elegido, **junto con tu clave**: tu pregunta, los mensajes anteriores de la conversación, extractos de las páginas encontradas y el texto y el nombre de los archivos que adjuntes. En el caso de una **imagen** adjunta, se envía el texto leído en ella y su descripción, hechos en tu dispositivo (ver parte 2): la imagen en sí nunca se envía. En las búsquedas de imágenes y vídeos, también se le envía tu pregunta para que la reformule. Sin Apple Intelligence, también se le envía tu primera pregunta (como máximo sus 500 primeros caracteres) para que escriba el título de la conversación, solo si ya le has dado tu consentimiento; si no, no se envía nada para el título, que sigue siendo el comienzo de tu pregunta. Antes del primer envío a cada proveedor, Triva te pide tu consentimiento; puedes retirarlo en Ajustes > Claves API.
- Los **PDF protegidos contra copia** solo se leen si permiten extraer su texto por motivos de accesibilidad. Si no es así, Triva no los lee en absoluto (ni en tu dispositivo ni en la nube) y te avisa.
- Algunos proveedores (OpenAI, Claude, Perplexity) también pueden **buscar en la web** a partir de tu pregunta, si activas este modo; esto se te cobrará en tu cuenta con ellos.
- Para mostrar la lista de modelos o comprobar tu clave, Triva también se pone en contacto con este proveedor con tu clave.
- Triva rechaza y borra las **cookies** que estos proveedores pudieran instalar.

### 3.4 Cuando descargas un modelo local

El modelo se descarga desde **Hugging Face**, que recibe el nombre del modelo solicitado y tu dirección IP.

### 3.5 Cuando abres un enlace

Los enlaces se abren en el **navegador integrado** de Triva (Safari integrado en iPhone y iPad, una ventana web en Mac). La web que se abre recibe lo mismo que recibiría desde cualquier navegador (dirección IP, solicitud de la página) y puede instalar cookies. Triva no ve ni guarda lo que haces en esas páginas. Se aplican las normas de la página. En el iPhone y el iPad, «Borrar todo» también elimina las cookies y los datos de esas páginas.

Si un enlace escrito en una respuesta no procede de sus fuentes, Triva te muestra primero el sitio y la dirección, y te pide que confirmes. Si lo abres, Triva suele recordar el nombre de dominio de ese sitio, en tu dispositivo, para no volver a preguntarte. Nunca recuerda los acortadores de enlaces que conoce, las direcciones de tu red local ni las direcciones de correo electrónico.

### 3.6 Cuando abres la pestaña «Descubrir»

Triva descarga los feeds de noticias de estos medios: Numerama, Frandroid, The Conversation, ESPN, ESPN Deportes, Variety, Deadline, The Hollywood Reporter, ARTnews, Billboard Español, elDiario.es. Estos reciben la solicitud del feed (y tu dirección IP). Las **imágenes de los artículos** de Numerama, Frandroid, ESPN y ESPN Deportes también se descargan de los servidores de estos editores, o de los que alojan sus imágenes, que entonces reciben tu dirección IP. Los demás medios no tienen imágenes en «Descubrir».

### 3.7 Cuando usas Siri o Atajos

El widget, Spotlight, la actividad en directo y la función para compartir no envían nada a Internet por sí mismos. «Hacer una pregunta a Triva» (Siri, Atajos) formula una pregunta real: sigue el mismo proceso que una pregunta formulada en la app (apartados 3.2 y 3.3), con el motor de IA que hayas elegido. Nunca se envía una pregunta a una IA en la nube sin tu consentimiento para ese proveedor: si no, Triva te pide que abras la app, y tu pregunta queda pendiente en la barra de entrada. Triva le envía a Siri o Atajos (Apple) tu pregunta, la respuesta, y el título y el enlace de las fuentes; lo que un atajo haga después con estos elementos depende del atajo que hayas creado. Siri y Atajos son servicios de Apple, que aplica sus propias normas (consulta la [política de privacidad de Apple](https://www.apple.com/legal/privacy/)).

### 3.8 Cuando usas Handoff

Handoff no envía nada a ningún servicio que Triva haya elegido: es el sistema de Apple el que transfiere, entre tus dispositivos conectados a la misma cuenta de iCloud, el anuncio (el texto de tu pregunta actual y el identificador de tu conversación, ver 2.1) y, si retomas la conversación, toda ella. Según la guía de seguridad de Apple sobre Handoff, tus dispositivos se reconocen gracias a tu cuenta de iCloud; cada uno guarda en su Llavero una clave que cifra y autentifica lo que envía, y el contenido del anuncio está protegido y se transfiere como un iMessage. Se transmite por Bluetooth; Apple aclara que, «en determinadas situaciones», estos mensajes pasan en su lugar por su servicio de notificaciones (APNs), es decir, por sus servidores. Para contenidos más pesados, la misma guía indica que algunas apps utilizan funciones de Apple que envían los datos a través de una conexión Wi-Fi directa entre los dos dispositivos: esta conexión está «cifrada (con TLS)», con una identidad compartida por el Llavero de iCloud y verificada con la tuya. Triva envía tu conversación mediante la función de Apple prevista para ello (los «flujos de continuación», que la documentación de Apple describe como una conexión del dispositivo que retoma la conexión con el dispositivo de origen); la guía de seguridad no la menciona, y lo que Triva puede afirmar al respecto se limita a eso. Esta guía tampoco dice si Apple guarda una copia: se aplican sus propias normas (consulta la [política de privacidad de Apple](https://www.apple.com/legal/privacy/)). El editor de Triva no recibe nada. En el dispositivo que retoma la conversación, esta se guarda en el historial local, como todas las demás. Para desactivarlo todo, desactiva «Continuar en mis otros dispositivos» en **Ajustes > Integraciones**; Handoff también tiene su propio ajuste en los ajustes de tu dispositivo. <!-- validé par Ben le 2027-01-01 -->

### 3.9 Cuando dictas por primera vez

Si el modelo de reconocimiento de voz de tu idioma aún no está en tu dispositivo, es el sistema de Apple el que lo descarga, no Triva: Apple recibe al menos la dirección IP de tu dispositivo y sabe qué modelo se solicita. Esta descarga no contiene nada de lo que dices, y Triva no envía tu voz a Apple. Una vez instalado el modelo, el dictado ya no necesita conexión a Internet. Apple aplica sus propias normas (consulta la [política de privacidad de Apple](https://www.apple.com/legal/privacy/)). Sin conexión a Internet y sin modelo, Triva te indica que tienes que conectarte una primera vez. <!-- validé par Ben le 2027-01-01 ; «sur l'appareil» confirmé par l'essai en mode Avion de Ben le 2026-12-02 -->

## 4. Los servicios externos siguen sus propias reglas

Los servicios de la parte 3 no están controlados por el editor de Triva. Cada uno decide qué guarda, durante cuánto tiempo y en qué país, según su propia política. Algunos están ubicados **fuera de la Unión Europea**, por ejemplo, en Estados Unidos; **DeepSeek indica que almacena los datos en China**. **Linkup indica que puede reutilizar las solicitudes, incluso para entrenar y mejorar su servicio**. Algunos establecen una **edad mínima**: por ejemplo, Tavily es solo para mayores de 18 años.

En cuanto a los servicios que elijas con **tu propia clave** (IA en la nube, Brave, Tavily, Linkup), eres tú quien tiene una cuenta con ellos: sus condiciones se aplican directamente a ti.

Políticas de privacidad (direcciones comprobadas el 14 de noviembre de 2026):

| Servicio | Política |
|---|---|
| OpenAI | https://openai.com/policies/eu-privacy-policy/ (esta política no cubre los contenidos enviados a través de la API: en ese caso se aplican las condiciones de OpenAI para empresas; consulta https://openai.com/policies/) |
| Claude (Anthropic) | https://www.anthropic.com/legal/privacy |
| Google Gemini | https://policies.google.com/privacy y https://ai.google.dev/gemini-api/terms (con una clave gratuita, Google puede usar tus envíos para mejorar sus productos) |
| Perplexity | https://www.perplexity.ai/hub/legal/privacy-notice |
| Groq | https://groq.com/privacy-policy |
| OpenRouter | https://openrouter.ai/privacy (luego envía tus mensajes a la empresa que gestiona el modelo elegido) |
| Mistral | https://legal.mistral.ai/terms/privacy-policy |
| DeepSeek | https://cdn.deepseek.com/policies/en-US/deepseek-privacy-policy.html |
| xAI (Grok) | https://x.ai/legal/privacy-policy |
| Together AI | https://www.together.ai/privacy |
| Fireworks AI | https://fireworks.ai/privacy-policy |
| Cerebras | https://www.cerebras.ai/privacy-policy |
| Brave Search | https://api-dashboard.search.brave.com/privacy-policy |
| Tavily | https://www.tavily.com/privacy |
| Linkup | https://www.linkup.so/privacy-policy (dirección comprobada el 27 de diciembre de 2026) |
| Apple | https://www.apple.com/legal/privacy/ |
| Hugging Face | https://huggingface.co/privacy |
| Open-Meteo | https://open-meteo.com/en/terms |
| Wikipedia (Wikimedia) | https://foundation.wikimedia.org/wiki/Policy:Privacy_policy |
| arXiv | https://info.arxiv.org/help/policies/privacy_policy.html |
| Marginalia Search | https://about.marginalia-search.com/article/privacy/ |
| OpenAlex | https://openalex.org/privacy |
| searx.space e instancias de SearXNG | Cada instancia la gestiona una persona o una asociación diferente, con sus propias normas. Lista: https://searx.space/ |

Si añades un **proveedor personalizado** o tu **propia instancia** de búsqueda, tú eliges: Triva no conoce sus reglas.

## 5. ¿Por qué se hacen estos envíos?

- Para **responder a tu pregunta**: es el servicio que le pides a Triva.
- Para **mantener la fiabilidad de la búsqueda** (lista y comprobación de instancias): sin esto, muchas búsquedas fallarían. Puedes desactivar esta función.

**Bases legales** (artículo 6 del RGPD):

- los envíos necesarios para responder a tu pregunta se basan en la **ejecución del servicio** que solicitas al usar Triva (consulta las [condiciones de uso](terminos.md));
- la actualización y la comprobación de las instancias se basan en el **interés legítimo** de mantener la fiabilidad de la búsqueda; puedes oponerte a ello desactivando la opción «Actualizar la lista automáticamente»;
- el envío a una IA en la nube se basa en tu **consentimiento**, que puedes retirar en cualquier momento en Ajustes > Claves API.

No tienes por qué usar estos servicios: sin IA en la nube ni clave, Triva funciona con Apple Intelligence o con un modelo local.

## 6. El papel del editor

El editor no recibe ninguno de tus datos. Pero es él quien ha diseñado Triva y ha elegido los servicios que se usan por defecto (instancias públicas, fuentes abiertas, actualizaciones automáticas). **Por precaución, actúa como responsable de estas decisiones** según el Reglamento General de Protección de Datos (RGPD): te informa aquí, responde a tus preguntas y no recopila nada.

En el caso de los envíos que decidas hacer tú mismo con tu propia clave o tu propio servicio, cada proveedor es responsable de lo que haga con tus datos.

## 7. Borrar tus datos

- **Borrar todo** (Ajustes, sección «Datos») elimina de un tirón, en este dispositivo: tu historial (conversaciones, mensajes, fuentes), tus favoritos, los sitios web que has aceptado abrir desde una respuesta, la caché de la pestaña «Descubrir», lo que pudiera quedar de la caché de red y de las cookies de versiones anteriores, las copias temporales de archivos adjuntos, lo que Triva ha publicado en el widget, en Spotlight y en la actividad en directo, los contenidos compartidos pendientes (iPhone y iPad) y, en iPhone y iPad, las cookies y los datos de las páginas web abiertas en el navegador integrado. Normalmente, la base de datos se vacía por completo y no queda ningún rastro. Si eso no es posible, Triva elimina los elementos uno por uno (dejando los mismos rastros temporales que una conversación eliminada por separado, ver más abajo) y te avisa si no se ha podido borrar alguna parte.
- «Borrar todo» **no elimina**: tus claves API, el motor, el proveedor y el modelo elegidos, tus consentimientos para las IA en la nube, tus instancias de búsqueda, el resto de ajustes (incluidos los de «Integraciones») ni los modelos locales descargados. Para eliminarlos: Ajustes > Claves API (o Claves de búsqueda), y Ajustes > Modelos MLX.
- **Desactivar** «Última pregunta en el widget» o «Historial en Spotlight» borra al instante lo que Triva había publicado; desactivar «Actividad en directo» detiene la que está en curso, y desactivar «Mostrar la pregunta» elimina la pregunta de la actividad en curso y de las que están a la espera de desaparecer; desactivar «Continuar en mis otros dispositivos» deja de ofrecer tu pregunta y tu conversación a tus otros dispositivos de inmediato (lo que ya haya recibido otro dispositivo ya no depende de Triva). Si el sistema rechaza una eliminación, Triva lo vuelve a intentar varias veces, y «Borrar todo» te avisa cuando algo no se ha podido borrar.
- Una **conversación eliminada por separado** desaparece inmediatamente de la aplicación (y de Spotlight; su actividad en directo terminada se elimina). Puede permanecer un tiempo en el archivo interno de la base, siempre protegido por el cifrado de tu dispositivo, hasta la limpieza automática de este archivo.
- **Eliminar la app** borra sus datos del dispositivo. A veces, las claves guardadas en el Llavero pueden quedarse ahí aunque elimines la app: elimínalas primero en los Ajustes de Triva.
- Los **datos de las páginas web abiertas en el navegador integrado** (cookies): en Mac no se guarda nada; en iPhone y iPad, al pulsar «Borrar todo» también se eliminan (al borrar la app también se borran).
- Lo que ya hayas **enviado** a un servicio externo (parte 3) no lo puede borrar Triva: solicítalo directamente a ese servicio. Lo mismo ocurre con lo que haya guardado en otro sitio un atajo que hayas creado (una nota, un archivo…).

## 8. Tus derechos

El RGPD te da derechos sobre tus datos: **acceder** a ellos, **corregirlos**, **borrarlos**, **oponerte** a su tratamiento, **limitar** su tratamiento, **recuperarlos** (portabilidad) y **retirar tu consentimiento** en cualquier momento.

- En cuanto a los datos **de tu dispositivo**, tú mismo ejerces estos derechos en la app: los ves, los borras y retiras tus consentimientos.
- Para los datos que se envían a un **servicio externo**, dirígete a ese servicio (enlaces de la parte 4).
- Si tienes alguna duda, escribe al editor: **benpodro@gmail.com**. Como el editor no tiene ninguno de tus datos, no puede enviártelos ni borrarlos por ti, pero te ayudará a saber a quién dirigirte.
- También puedes presentar una **reclamación ante la CNIL** (la autoridad francesa de protección de datos): https://www.cnil.fr/fr/plaintes. Si vives en otro país, también puedes dirigirte a la autoridad de protección de datos de tu país.

## 9. Si tienes menos de 15 años

En Francia, si tienes menos de 15 años, para ciertos usos de tus datos se necesita el consentimiento de uno de tus padres además del tuyo (Ley de Informática y Libertades, artículo 45). En el caso de Triva, esto afecta sobre todo a la **IA en la nube**: si tienes menos de 15 años, acepta el envío a un proveedor **junto con uno de tus padres**. Comprueba también la edad mínima que exige cada servicio (parte 4): algunos, como Tavily, están reservados para adultos.

## 10. Lo que Triva no hace

- No hace falta tener cuenta ni registrarse.
- Sin publicidad.
- No hay mediciones de audiencia ni estadísticas de uso. Triva no envía por sí misma ningún informe de error. Si has activado, en los ajustes de tu dispositivo, compartir los análisis con los desarrolladores, Apple puede enviar al editor informes de fallos sin revelar tu identidad.
- Sin seguimiento entre apps o sitios web, sin identificador publicitario.
- No hay decisiones automatizadas que te afecten: Triva no toma ninguna decisión sobre ti que tenga efectos jurídicos o te afecte de manera significativa (RGPD, artículo 22).
- El editor no vende ni comparte datos: no tiene ninguno.
- No tiene acceso a tu ubicación, a tus contactos ni a tu cámara. Triva solo usa el **micrófono** cuando tocas el botón del micrófono (o el comando «Pregunta por voz»), el tiempo necesario para dictar tu pregunta, y no guarda ninguna grabación (véase 2.2). No tiene acceso a toda tu galería de fotos: para adjuntar una foto, la eliges en el selector del sistema, y Triva solo recibe las que tú elijas. Triva solo lee los archivos, imágenes y textos que tú mismo eliges adjuntar, pegar o compartir con Triva. Triva puede solicitar acceso a la **red local**, pero solo si añades una instancia de búsqueda alojada en tu casa.

## 11. Cambios en esta política

Si Triva cambia la forma en que trata tus datos, esta página se actualizará y cambiará la fecha. Si algún cambio afecta a lo que se envía a una IA en la nube, Triva te volverá a pedir tu consentimiento en la app.

## Historial de versiones

| Versión | Fecha | Cambios |
|---|---|---|
| 1.0 | 18 de noviembre de 2026 | Primera versión. |
| 1.1 | 25 de noviembre de 2026 | Se han añadido el widget, Spotlight, la actividad en directo, compartir con Triva, Siri y Atajos, el portapapeles y la galería de fotos (secciones 2.1, 3.7, 7 y 10); regla para borrar las copias temporales de los archivos. |
| 1.2 | 26 de noviembre de 2026 | Se ha añadido Handoff, incluyendo el envío de toda la conversación al dispositivo que la retoma (secciones «En resumen», 2.1, 3.8 y 7). |
| 1.3 | 2 de diciembre de 2026 | Se han añadido el dictado (micrófono) y la lectura en voz alta (secciones «En resumen», 2.2, 3.9 y 10). |
| 1.4 | 9 de diciembre de 2026 | Imágenes adjuntas descritas en el dispositivo por Apple Intelligence (parte 2) y lo que de ellas se envía a una IA en la nube (parte 3.3); el título de una conversación, que muestran el widget y Spotlight, suele resumir tu primera pregunta (si no, es el comienzo de tu pregunta) y lo escribe Apple Intelligence o, si no la tienes, el motor de IA que hayas elegido, lo que envía los 500 primeros caracteres de tu primera pregunta al proveedor en la nube elegido si ya has dado tu consentimiento (partes 2.1 y 3.3); la nube privada de Apple, que Triva no usa hoy (parte 3.3). |
| 1.5 | 26 de diciembre de 2026 | Ya no hay caché de red en el disco; sitios aceptados recordados en el dispositivo (solo el nombre de dominio) y confirmación de los enlaces que no proceden de las fuentes; cookies de los proveedores de IA rechazadas; modelos locales fuera de las copias de seguridad (partes 2, 3.3, 3.5 y 7). |
| 1.6 | 27 de diciembre de 2026 | Se ha añadido Linkup, un servicio de búsqueda opcional con tu propia clave (partes 2, 3.2 y 4). |
