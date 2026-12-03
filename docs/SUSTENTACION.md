# Sustentación: Plataforma Club Atlético Sucre

Guion para una presentación de 10 a 15 minutos, explicaciones técnicas, preguntas probables y plan B.

## Antes de empezar (checklist)

**El día anterior**
- [ ] Grabar un video de respaldo de 3 a 4 minutos con el recorrido completo, siguiendo este guion. Guardarlo en el PC y en
      una memoria USB.
- [ ] Tomar capturas de cada panel y guardarlas en `docs/capturas/`, que no se suben al repo si tienen datos personales.
- [ ] En producción, entrar como admin y crear un **profesor de demostración** desde **Admin → Profesores → Nuevo profesor →
      Crear cuenta**, asignado a una categoría.
- [ ] Revisar que exista el padre de prueba con un hijo **aprobado** en la categoría de ese profesor.
- [ ] Probar en local que todo corre: `uvicorn` y `npm start` (ver [Plan B](#plan-b)).

**10 minutos antes**
- [ ] Revisar en [cron-job.org](https://cron-job.org) → History que el monitor de `/health` responde 200 cada 10 minutos
      (ver "Mantener el servicio activo" en el README). Con eso Render ya está despierto.
- [ ] Ejecutar `scripts\despertar.bat` de todas formas. Debe mostrar 4 veces OK.
- [ ] En el celular, la app **v1.1.0** instalada y con sesión del padre de prueba. Tener a mano el celular del profesor
      y del admin para cambiar de cuenta (es el mismo login).
- [ ] Abrir 4 ventanas del navegador: una normal y 3 de incógnito o con perfiles distintos, para tener cada rol con su sesión:
  1. Sitio público, sin sesión.
  2. Padre de prueba.
  3. Profesor de demostración.
  4. Administrador.
- [ ] Ya con sesión iniciada en las ventanas 2, 3 y 4, para no escribir contraseñas frente al público.
- [ ] Abrir también https://proyecto-final-atletico-sucre.onrender.com/docs y este archivo.
- [ ] Zoom del navegador al 110-125 % para el proyector. Celular a mano para mostrar la vista móvil.

> Las contraseñas **no** están en el repositorio. Las tienes tú: el admin usa la suya y las cuentas de demostración las
> creaste tú.

## Guion (unos 13 minutos)

### 1. Problema y solución (1 min)
**Decir:** "El Club Atlético Sucre de Ipiales tiene más de 15 años formando niñas y niños. Las inscripciones, la asistencia y
los pagos se llevaban en papel y por WhatsApp. Construimos una plataforma con sitio público, registro en línea y un panel
para cada rol: padre, profesor y administrador. Además incluye un modelo que alerta qué deportistas podrían retirarse."

**Mostrar:** el diagrama de arquitectura del README (sección "Arquitectura").

### 2. Sitio público (1,5 min), ventana 1
1. Inicio: video, lema y botones "Inscribe a tu hijo" y WhatsApp.
2. Bajar por categorías por año de nacimiento, horarios por turno, sedes, cuerpo técnico, costos y uniformes, y galería.
3. **Decir:** "Los horarios, categorías y profesores vienen de la API: el admin los cambia sin tocar código."
4. Mostrar en el celular, o con F12 → vista móvil a 360 px, que todo se adapta.

### 3. Registro de un padre (2 min), ventana 1
1. **Inscribe a tu hijo**: un asistente de 4 pasos.
2. Paso 1, acudiente y cuenta: mostrar una validación en español (celular inválido o contraseña corta). **Decir:** "No
   pedimos correo: el usuario es el celular de WhatsApp del acudiente, porque en el club todo se comunica por WhatsApp."
3. Paso 2, el acudiente; paso 3, uno o dos hijos. **Decir:** "La categoría se asigna sola por año de nacimiento, y las niñas
   pueden ir a Femenino. Es el patrón Strategy."
   Mostrar el **número de camiseta**: solo se ofrecen los libres del 1 al 100 en esa categoría, y un hermano no puede
   elegir el mismo. **Decir:** "Si dos familias eligen el mismo número al mismo tiempo, un índice único parcial en
   PostgreSQL detiene a la segunda: recibe 'Ese número ya no está disponible, elige otro' y la lista se recarga."
4. Paso 4, las autorizaciones: **Ley 1581 obligatoria** y uso de imagen opcional. **Decir:** "Guardamos la versión del texto,
   la fecha y la IP."
5. Se puede enviar o detenerse antes de enviar, para no crear datos. **Decir:** "Todo se guarda en una sola transacción: si
   algo falla no queda nada a medias (Unit of Work)."

### 4. Panel del padre (2 min), ventana 2
1. **Mis hijos**: tarjeta con estado de inscripción, categoría y foto privada.
2. Abrir un hijo:
   - **Ficha y horario**: solo los entrenamientos de su turno. Si estudia en la mañana, entrena en la tarde.
   - **Asistencia** con porcentaje.
   - **Pagos**: meses pagados, en revisión, por vencer y en mora. Pulsar **Enviar comprobante por WhatsApp**: se abre el chat
     del club con "Comprobante de [niño] – [mes] – $[valor]" y el padre adjunta la foto. La subida en la web sigue como
     alternativa.
   - **Observaciones** del profesor.
3. **Seguridad en vivo:** cambiar en la URL `/padre/hijos/ID` por el ID de un hijo de otra familia. Aparece "no encontrado".
   **Decir:** "Respondemos 404 y no 403, para no revelar que ese niño existe."
4. **App Android (v1.1.0)**: en el celular, abrir "Atlético Sucre" con la sesión del padre: Mis hijos → Pagos →
   **Subir comprobante** con la cámara, o **Enviar comprobante por WhatsApp**. Luego salir y entrar con el celular del
   **profesor**: la misma app abre su panel (Asistencia, Categorías, Avisos). **Decir:** "Es un solo login: la API dice el
   rol y la app abre el panel que corresponde; un rol no puede abrir las pantallas de otro. El APK no se compila en un
   PC: GitHub Actions lo prueba, toma 324 capturas en 6 tamaños de pantalla, lo firma con una llave guardada como secreto
   y lo publica en Releases cuando creamos un tag."

### 5. Panel del profesor (2 min), ventana 3
1. **Asistencia de hoy**: elegir el entrenamiento y marcar a todos presentes con un toque; cambiar uno a "tarde" y guardar.
   **Decir:** "La planilla solo trae a los niños del turno de ese entrenamiento."
2. **Mis categorías** → abrir un deportista: datos de salud y contacto de emergencia (solo los ve su profesor), dorsal y
   posición, si está al día con los pagos y observaciones.
3. **Avisos**: publicar uno para su categoría. Le llega solo a los padres de esa categoría, y **Compartir por WhatsApp** lo
   deja listo para pegar en el grupo de la categoría.

### 6. Panel del administrador (2 min), ventana 4
1. **Resumen**: estadísticas y deportistas por categoría.
2. **Inscripciones**: aprobar con categoría y cuota, o rechazar con motivo (si se aprueba, el niño aparece en la planilla del
   profesor). Aparece **Avisar por WhatsApp** con el mensaje para la familia.
   **Recordatorios**: mensualidades por vencer, vencidas y comprobantes rechazados; **Enviar por WhatsApp** abre el chat del
   acudiente con un mensaje amable y lo marca "enviado hoy". Los textos se editan en **Ajustes**.
   **Profesores** o **Deportistas**: **Generar clave temporal**, que es como se recupera una contraseña sin correo.
3. **Pagos**: verificar el comprobante que reportó el padre; mostrar "en mora" con el botón de recordatorio por WhatsApp y la
   exportación a CSV.
4. **Profesores**: crear la cuenta, y activarla o desactivarla. **Ajustes**: tarifas, día de pago, Nequi y WhatsApp.
5. **En la app, como admin** (opcional, 30 s): Inicio, Inscritos, Pagos y Cobros abajo; en **Más → Galería: subir
   fotos**, tomar una foto y publicarla. Aparece en la galería del sitio público. **Decir:** "La app reduce la foto antes
   de subirla; exportar CSV y ordenar la galería quedan en la web porque son tareas de computador."

### 7. Riesgo de deserción (1,5 min), ventana 4
1. **Admin → Riesgo de deserción**. Leer el aviso: **"Modelo de demostración entrenado con datos sintéticos"**.
2. Mostrar los contadores alto, medio y bajo, filtrar por "alto" y abrir un caso: probabilidad, los 2 o 3 factores en
   palabras (por ejemplo "Asistencia de 31 % en los últimos 30 días") y el botón para escribir al acudiente.
3. **Ver detalles del modelo**: regresión logística contra random forest. **Decir:** "Elegimos el de mayor recall: preferimos
   una falsa alarma a no detectar a un niño que se va."

### 8. Cierre (1 min)
- **Calidad:**
  - 200 pruebas del backend, 47 del frontend y las de la app con 324 capturas;
  - axe sin violaciones en 23 páginas;
  - Lighthouse con 100 en accesibilidad, buenas prácticas y SEO (ver la [tabla](#lighthouse)).
- **App Android para padres, profesores y administradores:** el APK se construye y se firma en GitHub Actions y se descarga
  desde la web con botón y QR (APK universal; en Releases también hay uno por procesador, más liviano).
- **Pendiente:** reentrenar el modelo cuando el club tenga datos reales de retiros.
- **Decir:** "Todo está desplegado y en uso: Vercel, Render y Supabase, con costo cero."

## Cómo explicar la parte técnica

### Arquitectura (30 s)
"Son tres capas desplegadas por separado:
- El **frontend** en Angular está en Vercel. Es una SPA que solo habla con la API.
- La **API** en FastAPI está en Render. Tiene toda la lógica y la seguridad.
- **Supabase** guarda la base PostgreSQL y los archivos privados.

El navegador nunca toca la base ni el Storage. Para una foto, la API verifica quién la pide y responde con una URL firmada que
vence en minutos."

Dentro de la API, el orden es **router → service → repository → modelo**:
- El router traduce HTTP.
- El servicio aplica las reglas del club.
- El repositorio habla con la base.

### POO y patrones (1 min)
- **Herencia:** `SqlAlchemyRepository` → `PlayerRepository`, `PaymentRepository`…; `DomainError` → `NotFound`, `Conflict`…
- **Polimorfismo:**
  - `CategoryStrategy` con `BirthYearRangeStrategy` o `AgeAtCutoffStrategy`;
  - `FileStorage` local o Supabase, y las plantillas de mensajes de WhatsApp (Template Method);
  - `Storage` local o Supabase.

  El servicio llama a `assign()` o a `save()` sin saber cuál implementación recibe.
- **Encapsulamiento:** la regla de "al día" vive en `MonthlyDueDayPolicy`. El mes en que se aprueba la inscripción es de
  gracia y nunca queda en mora.
- **Patrones:** Repository, Service Layer, Dependency Injection, Strategy, Factory, Policy, Unit of Work y Singleton
  diferido (el modelo de ML). La tabla del README dice en qué archivo está cada uno.

### Seguridad (1 min)
| Tema | Qué decir |
|---|---|
| **bcrypt** | "Las contraseñas se guardan con bcrypt: un hash lento con sal. Ni nosotros podemos leerlas." |
| **JWT** | "Al iniciar sesión, la API firma un token con HS256 que dura 8 horas y lleva el id y el rol. El frontend lo envía en el encabezado `Authorization` y solo a nuestra API." |
| **Roles** | "Padre, profesor y admin (un profesor con `is_admin`). Máximo 2 admins, creados solo desde una variable de entorno. Un CHECK de la base impide que un padre sea admin." |
| **404 en lugar de 403** | "Si un padre pide un hijo ajeno, decimos 'no existe'. Con un 403 confirmaríamos que el niño está registrado." |
| **Pruebas de roles** | "Hay una prueba automática que recorre todas las rutas privadas: sin sesión deben dar 401 y con el rol equivocado 403." |
| **Límite de intentos** | "5 intentos fallidos por celular en 15 minutos en el login (cuenta cualquier forma de escribir el número) y 20 por IP. Después, mensaje en español y 429." |
| **Sin correo** | "Recuperar la contraseña es por WhatsApp: el admin genera una clave temporal aleatoria, que obliga a crear una nueva al entrar, y se la envía con un enlace wa.me." |
| **Archivos** | "Solo JPG, PNG o WEBP de hasta 5 MB. Revisamos la firma real de los bytes y les damos un nombre aleatorio." |
| **RLS** | "En Supabase activamos Row Level Security en todas las tablas sin políticas. La API pública de Supabase no puede leer nada; solo nuestra API, con su conexión directa." |
| **Encabezados** | "CSP estricta, HSTS, `X-Frame-Options` y `nosniff`, y CORS solo para nuestro dominio de Vercel y localhost." |
| **Ley 1581** | "La autorización de datos es obligatoria y queda registrada con la versión, la fecha y la IP. Los datos de salud solo los ven el acudiente, el profesor de la categoría y el admin." |

### Modelo de predicción (1 min)
- "Es **clasificación binaria**: ¿se retira o no?"
- **Variables:** asistencia de 30 y 60 días, faltas seguidas, meses en mora, pagos rechazados, antigüedad, edad y jornada.
- **Datos sintéticos, dicho con honestidad:** "El club no tiene historial de retiros. Generamos 2000 deportistas con reglas
  documentadas y semilla fija, para que sea reproducible. El panel lo dice en grande. Cuando haya datos reales, se cambia la
  fuente y se reentrena con un comando."
- **Validación:** "Validación cruzada estratificada de 5 particiones. La regresión logística logró recall 0,79 y ROC-AUC 0,90,
  y le ganó al random forest. Además es interpretable: podemos decir por qué marcó a cada niño."
- **Explicación por niño:** "Cambiamos cada variable por el valor típico de quienes se quedan y medimos cuánto baja el riesgo.
  Las que más lo bajan son los factores que mostramos."

## Preguntas probables

1. **¿Por qué FastAPI y Angular?**
   FastAPI valida con Pydantic, genera la documentación `/docs` sola y es rápida de escribir en Python, el mismo lenguaje del
   modelo de ML. Angular trae router, formularios reactivos, guards e interceptores de fábrica, y con signals la interfaz se
   actualiza sin librerías extra.

2. **¿Cómo evitan que un padre vea los datos de otro niño?**
   Cada endpoint de `/me` pasa por `AccessPolicy`, que busca al deportista **dentro de los hijos del acudiente de la sesión**.
   Si no está, responde 404. El id que viene en la URL nunca se usa solo. Hay pruebas para la ficha, la foto, los pagos y los
   comprobantes.

3. **¿Por qué 404 y no 403?**
   El 403 confirma que el recurso existe. Con 404, alguien que pruebe ids no sabe si el niño está registrado. Así protegemos
   datos de menores.

4. **¿Dónde se guarda el token y qué pasa si lo roban?**
   En `localStorage`, y solo se envía a la URL de la API (el interceptor lo verifica). Dura 8 horas. La CSP sin scripts
   externos reduce el riesgo de XSS, que es la forma de robarlo. Desactivar la cuenta bloquea el acceso: la API revisa
   `is_active` en cada petición.

5. **¿Qué es RLS y por qué lo activaron si la API ya controla el acceso?**
   Row Level Security es de PostgreSQL. Supabase expone una API pública con una clave anónima; con RLS activado y sin políticas
   esa vía no lee nada. Es defensa en profundidad: si alguien consigue la clave pública, no obtiene datos.

6. **¿Cómo se asigna la categoría?**
   Con el patrón Strategy: `BirthYearRangeStrategy` busca la categoría cuyo rango de años incluye el año de nacimiento, y las
   niñas pueden ir a Femenino. El admin puede cambiarla al aprobar. Si mañana el club usa la edad a una fecha de corte, se usa
   `AgeAtCutoffStrategy` sin tocar el servicio.

7. **¿Cómo saben si un niño está al día?**
   `MonthlyDueDayPolicy`: la mensualidad vence el día 5 (configurable) y un mes sin pago verificado después de esa fecha queda
   en mora. El mes en que se aprobó la inscripción es de gracia. El padre reporta el pago con comprobante y el admin lo
   verifica o lo rechaza; el efectivo lo registra el admin directamente.

8. **¿El modelo de riesgo sirve si los datos son inventados?**
   Hoy demuestra el **proceso completo**: variables calculadas desde la base real, entrenamiento, comparación, métricas,
   explicación y uso en el panel. Los números no describen al club todavía; por eso dice "demostración". Con 6 a 12 meses de
   asistencia y retiros reales se reentrena con `python -m ml.train` y el resto no cambia.

9. **¿Por qué recall y no accuracy?**
   Las clases están desbalanceadas (pocos se retiran) y los errores no cuestan lo mismo. Una falsa alarma cuesta una llamada
   amable; no detectar a un niño que se va significa perderlo. El recall mide cuántos de los que se van detectamos.

10. **¿Por qué regresión logística y no random forest?**
    En validación cruzada tuvo mejor recall (0,791 contra 0,776) y ROC-AUC (0,899 contra 0,889). Además es interpretable, pesa
    2 KB y cabe en los 512 MB del plan gratis de Render.

11. **¿Cómo protegen los archivos (fotos y comprobantes)?**
    Están en un bucket **privado**. La API valida tipo, tamaño y firma al subir y les pone un nombre aleatorio. Al pedirlos,
    verifica que el usuario tenga derecho y responde con una URL firmada que vence en minutos. Sin sesión, 401. Las fotos de
    la galería que sube el admin desde la app están en el mismo bucket privado; el sitio las muestra por
    `/public/gallery/{id}/image`, que solo entrega fotos de la galería.

12. **¿Qué pasa si alguien intenta adivinar contraseñas?**
    Después de 5 intentos fallidos con un celular en 15 minutos, o 20 desde una IP, la API responde 429 con "Demasiados intentos
    fallidos… Intenta de nuevo en N minutos". No hay recuperación por correo: el admin genera una clave temporal de 10
    caracteres que obliga a crear una nueva al entrar y se la envía por WhatsApp.

13. **¿Cómo probaron que funciona?**
    - 200 pruebas en pytest, sobre una base SQLite temporal, nunca la real: flujos completos (registro → aprobación →
      asistencia → pagos), aislamiento entre familias, roles en todas las rutas, límite de intentos, archivos, encabezados y el
      modelo.
    - 47 pruebas en Vitest para el frontend.
    - En la app, pruebas de modelos, validaciones, registro, profesor y admin, y 324 capturas (27 pantallas × 6 tamaños ×
      2 tamaños de letra) que fallan si algo se desborda.
    - axe-core sin violaciones en 23 páginas a 360, 768 y 1280 px, y Lighthouse en producción.

14. **¿Cuánto cuesta mantenerlo y qué limitaciones tiene?**
    Cero pesos: planes gratis de Vercel, Render y Supabase. La limitación principal es que Render se duerme tras 15 minutos y
    la primera visita tarda unos 50 s. Lo evitamos con **cron-job.org**, que visita `/health` cada 10 minutos: esa ruta no
    consulta la base en cada visita (solo un `SELECT 1` cada 6 horas, que además evita que Supabase pause el proyecto) y no
    llena los logs. Ojo: el plan gratis da 750 horas al mes por workspace; un servicio despierto todo el mes cabe, dos no.
    Con el plan Starter (unos 7 dólares al mes) no se duerme. La web y la app conservan "Conectando con el servidor…".

15. **¿Qué falta y qué harían después?**
    - Publicar la app en Google Play (hoy se instala como APK desde la web).
    - Notificaciones por WhatsApp en lote y el carnet digital.
    - Reentrenar el modelo con datos reales.
    - Pagos en línea, si el club lo decide.

## Plan B

| Si falla… | Qué hacer |
|---|---|
| **Render no despierta** (`despertar.bat` da ERROR en el paso 1) | Esperar 1 minuto y repetir. Si sigue, revisar Logs en dashboard.render.com. Si no se arregla en 2 minutos, **pasar a local**. |
| **Supabase** (paso 2 con ERROR, o error 500 de base de datos) | El proyecto pudo pausarse por inactividad: entrar a supabase.com → proyecto → **Restore**, que tarda 1 o 2 minutos. Mientras tanto, **local**. |
| **Vercel** (paso 3 o 4 con ERROR) | Abrir el sitio en local con `npm start`, apuntando a la API local. |
| **No hay internet** | **Local** completo: backend con SQLite y cuentas del seed, y frontend en localhost. El modelo de riesgo funciona igual. |
| **Algo raro en vivo** | Mostrar el **video de respaldo** o las capturas y seguir explicando. No depurar frente al jurado. |

### Correr en local en 2 minutos (CMD)
Ventana 1, la API:
```cmd
cd /d D:\Users\User\Proyecto_Final_Atletico_Sucre\backend
.venv\Scripts\activate
python seed.py
uvicorn main:app --port 8000
```
Ventana 2, la web:
```cmd
cd /d D:\Users\User\Proyecto_Final_Atletico_Sucre\frontend
npm start
```
Abrir http://localhost:4200. Las cuentas de prueba del seed usan la contraseña de `SEED_PASSWORD` de tu `.env`:
padre 1 `300 000 0001`, padre 2 `300 000 0002` (Samuel aparece en riesgo **alto** y en **Recordatorios**) y profesor
`300 000 0010`. El admin local usa un celular de `ADMIN_PHONES`.

> **Prepáralo el día anterior:** el `.env` local debe tener `ENVIRONMENT=development` y ninguna `DATABASE_URL`, para usar
> SQLite y no Supabase. Corre los dos comandos una vez para comprobar que funcionan. Si el admin local pide cambiar la
> contraseña, hazlo antes.

## Lighthouse

Página de inicio en producción (https://proyecto-final-atletico-sucre.vercel.app), medida con Lighthouse 12.8 en Chrome headless.

| Modo | Momento | Rendimiento | Accesibilidad | Buenas prácticas | SEO |
|---|---|---|---|---|---|
| Móvil | Antes de la Fase 9 | 60 | 96 | 100 | 92 |
| Móvil | Después | **76-88** | **100** | 100 | **100** |
| Escritorio | Antes de la Fase 9 | 75 | 96 | 100 | 92 |
| Escritorio | Después | **89-94** | **100** | 100 | **100** |

**Qué se corrigió:**
- CLS de 0,93 a 0: el footer ya no salta mientras carga la página.
- Contraste del botón de WhatsApp.
- Nombre accesible del logo.
- `robots.txt` y `sitemap.xml`.
- Escudos y pósters en WEBP, de 132 KB a 17 KB el escudo.
- Video del inicio sin descarga en celulares hasta dar play.
- Fuente Oswald servida desde el sitio y precarga del póster, que es el elemento LCP.

El rendimiento se da como rango de 3 o 4 mediciones: varía entre corridas y depende también de la API en Render (plan gratis), porque el inicio pide horarios y categorías;
puede variar entre mediciones.

## Después de la demo: limpieza de producción

Hazlo con tu cuenta de admin en https://proyecto-final-atletico-sucre.vercel.app y en los paneles de Supabase y Render.

1. **Inscripciones de prueba.** En **Admin → Inscripciones**, rechaza con motivo "Registro de prueba" cada deportista de
   prueba (por ejemplo "Prueba Producción Hijo" y los que hayas creado en la demo). Si alguno ya estaba aprobado, ve a
   **Admin → Deportistas**, busca al deportista y cambia su estado a **Inactiva**. Así sale de las planillas, de la mora y del panel de
   riesgo.
2. **Profesor de demostración.** En **Admin → Profesores**, pulsa **Desactivar cuenta** y luego, en **Editar perfil**, quita
   "Visible en el sitio". En **Categorías y horarios**, devuelve cada categoría a su profesor real.
3. **Padres de prueba** (el de "Prueba Producción" y los que crees en la demo). El panel no desactiva cuentas de padres. En
   Supabase → **SQL Editor**, revisa primero cuáles son (por el apellido del acudiente o su celular):
   ```sql
   select u.id, u.phone, g.first_names, g.last_names, u.is_active
   from users u join guardians g on g.user_id = u.id
   where g.last_names ilike '%prueba%' or u.email like '%@atleticosucre.test';
   ```
   y luego desactiva esos id:
   ```sql
   update users set is_active = false where id in (/* los id de la consulta anterior */);
   ```
   Una cuenta desactivada no puede iniciar sesión y su token deja de servir en la siguiente petición.
4. **Archivos de prueba en Storage.** En Supabase → **Storage → atletico-sucre**, borra las carpetas
   `players/<id>/` y `receipts/<id>/` de los deportistas de prueba. Los id salen de esta consulta en el SQL Editor:
   ```sql
   select id, first_names, last_names from players where guardian_id in
     (select g.id from guardians g where g.last_names ilike '%prueba%');
   ```
5. **Pagos de prueba.** En **Admin → Pagos**, rechaza con motivo "Prueba" los pagos reportados por cuentas de prueba, para
   que no sumen en los totales ni en el CSV.
6. **Datos reales del club.** En **Admin → Ajustes y app**, revisa con el cliente:
   - inscripción ($20.000) y mensualidad ($65.000);
   - día de pago (5) y descuento por hermanos;
   - **número y titular de Nequi**, que hoy están vacíos;
   - **WhatsApp del club**;
   - instrucciones de pago, tienda de uniformes y texto y versión de la política de datos.

   En **Categorías y horarios**, confirma las sedes, los horarios y el profesor de cada categoría. En **Profesores**,
   confirma las fotos y los cargos.
7. **Seguridad de Render.** En Render → **Environment**:
   - confirma que `SECRET_KEY` tenga un valor largo y aleatorio (si falta, la API la deriva de `DATABASE_URL`);
   - confirma que `ENVIRONMENT=production`;
   - confirma que `FRONTEND_ORIGIN` sea solo la URL de Vercel.

   Si alguna vez compartiste en pantalla o por chat una contraseña real o la `DATABASE_URL`, cámbiala: Supabase → **Database
   → Reset password**, y luego actualiza `DATABASE_URL` en Render.
8. **Supabase sin pausa.** El plan gratis pausa el proyecto tras 7 días sin actividad. Si el club lo va a usar, entra al
   menos una vez por semana o considera un plan pago.
