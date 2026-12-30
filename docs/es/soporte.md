<!-- Traducción al español de docs/assistance.md: la versión francesa es la que prevalece. -->

# Asistencia de Triva

*Última actualización: 27 de diciembre de 2026*

*Esta es una traducción. En caso de diferencia, la [versión francesa](../assistance.md) prevalece.*

## Contáctanos

Escríbenos a **benpodro@gmail.com**. Te responderemos lo antes posible, normalmente en unos días. Triva la hace un pequeño equipo familiar, sin servicio de atención al cliente.

En tu mensaje, indica si puedes qué dispositivo usas (iPhone, iPad o Mac), la versión del sistema y la versión de Triva (Ajustes, justo al final).

**Nunca pongas tu clave API en un correo electrónico.** Nadie de Triva te la va a pedir.

## Informar de un problema o de un contenido

- **Una respuesta falsa, impactante o peligrosa**: en Triva, Ajustes > «Informar de un problema», o escribe a **benpodro@gmail.com**. Puedes pegar la pregunta y la respuesta, si quieres: no se envía nada sin ti.
- **Un error**: describe lo que estabas haciendo, qué pasó y qué esperabas que pasara.
- **Si eres un sitio web o un autor** y no quieres que Triva lea tus páginas, o crees que alguno de tus contenidos se está usando mal: escríbenos y lo revisaremos enseguida.

Como Triva no tiene servidor, el editor no ve tus conversaciones: no puede recuperarlas ni corregirlas a distancia.

## Preguntas frecuentes

### ¿Triva es de verdad gratis?

Sí: sin precios, sin publicidad, sin compras integradas, sin cuenta. Los únicos gastos posibles provienen de los servicios que **tú** conectas con tu propia clave (una IA en la nube, Brave, Tavily, Linkup): ellos te cobran directamente.

### ¿Se necesita una clave API?

No. Sin ninguna clave, Triva funciona con **Apple Intelligence** (en dispositivos compatibles) o con un **modelo local (MLX)** que te descargues, y con motores de búsqueda gratuitos.

Una clave solo te sirve si quieres usar una IA en la nube (motor «Clave API personal», pantalla «Claves API») o un servicio de búsqueda de pago (pantalla «Claves de búsqueda»: Brave, Tavily, Linkup). Tú mismo creas la clave en la web del proveedor y cumples con sus condiciones, **incluida la edad mínima** (Tavily: 18 años).

### ¿Dónde se guarda mi clave? ¿Quién la ve?

En el **Llavero** de tu dispositivo (el almacén de contraseñas de Apple). Solo se envía al proveedor correspondiente, directamente desde tu dispositivo. El editor de Triva nunca la ve.

### ¿Qué hace Triva con mis datos?

Nada pasa por el editor: **Triva no tiene servidor**, ni publicidad, ni estadísticas, ni seguimiento. Tu historial se queda en tu dispositivo. Para responder, Triva envía tu pregunta directamente a los servicios necesarios (buscadores, IA elegida). Todo está detallado en la [política de privacidad](privacidad.md).

### ¿Cuál es la diferencia entre los motores de IA?

- **Apple Intelligence, en el dispositivo** y **Modelo local (MLX)**: la respuesta se genera **en tu dispositivo**. Tu pregunta no se envía a ninguna IA externa (la búsqueda en la web, en cambio, siempre pasa por Internet).
- Triva no usa hoy la **nube privada de Apple**: con Apple Intelligence, todo se hace en tu dispositivo.
- **Clave API personal**: la respuesta la genera el proveedor de servicios en la nube que hayas elegido, con tu clave. Triva te pide tu consentimiento antes del primer envío.

La insignia del motor, en la pantalla de búsqueda, siempre indica qué motor de IA responde y si tu pregunta se envía a una IA en línea.

### Los modelos locales (MLX) ocupan mucho espacio

Sí, desde unos cientos de MB hasta varios GB. Puedes borrarlos en Ajustes > «Modelos MLX». Se descargan desde Hugging Face.

### ¿Cómo lo borras todo?

Ajustes, sección «Datos» > **«Borrar todo»**: se eliminan del dispositivo tu historial, tus favoritos y las cachés. Tus claves, tus ajustes y los modelos locales se conservan: elimínalos en «Claves API», «Claves de búsqueda» y «Modelos MLX». Lo que ya hayas enviado a un servicio externo deberá borrarse allí. Detalles: [política de privacidad, parte 7](privacidad.md).

### ¿Qué son las «instancias de SearXNG»?

SearXNG es un motor de búsqueda libre que voluntarios y asociaciones ejecutan en sus propios servidores (cada servidor es una «instancia»). Triva utiliza por defecto instancias **públicas** y cambia a otra si una no responde. También puedes añadir tu propia instancia en Ajustes > Avanzado > «Instancias de SearXNG».

Para mantener la lista actualizada, Triva descarga de vez en cuando el directorio público searx.space y prueba algunas instancias con la palabra «test» (nunca tus preguntas). Puedes desactivar esta función en Ajustes > Avanzado > «Actualizar la lista automáticamente».

### La búsqueda no funciona o va lenta

Las instancias públicas a veces están saturadas o bloquean las aplicaciones. Inténtalo de nuevo un poco más tarde, añade otra instancia o utiliza una clave Brave, Tavily o Linkup (Ajustes > «Claves de búsqueda») para una búsqueda más fiable.

### ¿Por qué Triva no lee algunas páginas web?

Algunas páginas piden que no las lean programas automáticos, mediante un archivo llamado `robots.txt`. Triva se presenta honestamente con el nombre «Triva» y, cuando lee las fuentes automáticamente, **respeta esa negativa** (como las señales «noai» o «tdm-reservation» de algunas páginas): no lee esas páginas, pero te muestra su título, un extracto del buscador y su enlace. Si aun así quieres que Triva tenga en cuenta una de esas páginas, pulsa **«Leer esta página»** debajo de la fuente: Triva la leerá entonces por ti, como lo haría un navegador.

Hay otras páginas que bloquean todas las apps, piden una suscripción o muestran su contenido de una forma que Triva no sabe leer. Abre el enlace de la fuente para ver la página en el navegador integrado de Triva.

### ¿Por qué Triva no lee uno de mis archivos PDF?

Algunos PDF están **protegidos contra la copia** por su autor. Triva solo lee un PDF protegido si este permite la extracción de su texto por motivos de accesibilidad (por ejemplo, para lectores de pantalla). Si no es así, Triva no lo lee en absoluto, ni siquiera con ningún motor de IA, y te avisa de que ese archivo no se puede leer. No hay ningún ajuste para saltarse esta restricción: es una decisión del autor del archivo.

### Veo contenido para adultos

Por defecto, Triva pide a los motores de búsqueda que filtren estos contenidos (nivel moderado). Verifica que Ajustes > «Avanzado» > «Filtrar contenidos para adultos» esté activado. Ningún filtro es perfecto: si un contenido impactante pasa, infórmalo.

### Triva me ha dado una respuesta incorrecta

Puede pasar: una IA puede equivocarse. Verifica siempre las fuentes citadas y señala la respuesta. Triva no sustituye a un médico, un abogado o un asesor financiero.

## Páginas útiles

- [Política de privacidad](privacidad.md)
- [Condiciones de uso](terminos.md)
- [Aviso legal](aviso-legal.md)
- [Licencias y atribuciones](licencias.md)
- Sitio web de Triva (en francés): [trivaweb.vercel.app](https://trivaweb.vercel.app/)
- Código fuente de Triva: [github.com/Ben-126/Triva](https://github.com/Ben-126/Triva)
