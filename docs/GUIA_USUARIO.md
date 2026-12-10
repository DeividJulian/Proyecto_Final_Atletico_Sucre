# Guía de Usuario — Club Atlético Sucre

> Plataforma web y app móvil para la escuela de fútbol Club Atlético Sucre ("Embajadores del Sur"), Ipiales, Nariño.

---

## 1. Introducción

Esta guía explica cómo usar la plataforma según tu rol:
- **Padres/Acudientes** — Inscriben hijos, ven asistencia, pagos y avisos.
- **Profesores** — Toman asistencia, publican avisos y registran observaciones.
- **Administradores** — Gestionan todo el club: inscripciones, pagos, categorías, sedes, noticias, galería y versión de la app.

La web está en: https://proyecto-final-atletico-sucre.vercel.app
La API en: https://proyecto-final-atletico-sucre.onrender.com
La app (APK) se descarga desde la web o GitHub Releases.

---

## 2. Acceso y Registro

### 2.1 Primer ingreso (Solo Padres)

1. Entra a la web y pulsa **"Inscribe a tu hijo"** o ve a **Registro**.
2. Completa **4 pasos**:
   - **Paso 1 - Acudiente y cuenta**: Tus datos personales y crea contraseña. El usuario es tu **celular de WhatsApp** (formato +57XXXXXXXXXX).
   - **Paso 2 - Hijos**: Añade uno o varios hijos. Para cada uno:
     - Nombres, apellidos, tipo y número de documento.
     - **Fecha de nacimiento** y **sexo** → la categoría se calcula sola.
     - **Número de camiseta (1–100)**: el sistema muestra solo los libres en su categoría. Elige uno disponible.
     - Colegio, jornada escolar (mañana/tarde), EPS, contacto de emergencia.
   - **Paso 3 - Autorizaciones**: Marca la casilla obligatoria de **tratamiento de datos (Ley 1581/2012)**. Opcional: uso de imagen.
   - **Paso 4 - Confirmar**: Revisa todo y envía.
3. La inscripción queda **Pendiente**. El club la revisa y te avisa por WhatsApp cuando sea **Aprobada**.

### 2.2 Ingreso posterior

- Web: Menú → **Ingresar** → Celular + Contraseña.
- App: Pantalla de login → Celular + Contraseña.
- Si olvidaste la contraseña: **"¿Olvidaste tu contraseña?"** → te enviamos un código temporal por WhatsApp (enlace `wa.me`).

### 2.3 Límites de seguridad

- 5 intentos fallidos → bloqueo 15 minutos (respuesta 429).
- Sesión dura 8 horas (configurable en `TOKEN_HORAS`).
- Rutas privadas sin sesión → 401.

---

## 3. Panel de Padre / Acudiente

Tras ingresar, ves el **Dashboard** con tarjetas por cada hijo:

| Sección | Qué ves / Qué haces |
|---------|---------------------|
| **Mis datos** | Tu perfil (nombre, documento, celular, dirección). Puedes editarlo. |
| **Mis hijos** | Lista de hijos con: categoría, horario, sede, estado de inscripción (Pendiente/Aprobada/Rechazada). |
| **Inscribir otro hijo** | Igual que en el registro inicial (Paso 2). La autorización de datos ya está dada. |
| **Asistencia** | Calendario semanal: ✓ Asistió, ✗ Faltó, ⏰ Llegó tarde, 📝 Excusa. Solo lectura. |
| **Pagos** | Estado de matrícula y mensualidades. **Subir comprobante** (foto o PDF) → queda *En revisión*. Admin verifica y marca *Verificado* o *Rechazado*. |
| **Avisos** | Comunicados del club y de los profesores de las categorías de tus hijos. |
| **Observaciones** | Notas de rendimiento que el profesor registre (solo lectura). |

> **Importante**: Solo ves datos de **tus** hijos. Intentar ver datos de otra familia da error 404.

---

## 4. Panel de Profesor

El admin crea tu usuario (rol `profesor`). Ingresas con tu celular y contraseña.

| Sección | Qué haces |
|---------|-----------|
| **Mis categorías** | Ver deportistas de cada categoría que te asignaron. |
| **Tomar asistencia** | Eliges fecha y categoría → lista de deportistas → marcas Presente/Ausente/Excusa/Llegó tarde. Se guarda al pulsar **Guardar asistencia**. |
| **Ficha del deportista** | Ves: datos de salud (EPS, alergias), dorsal, contacto de emergencia. Puedes **llamar a emergencia** (enlace `tel:`) y añadir **observaciones de rendimiento**. |
| **Avisos** | Publicas comunicados para una categoría o para todas. Llegan a los padres y a la app. |
| **Perfil** | Ves tus datos y categorías asignadas. |

> Los profesores **no** gestionan pagos, inscricciones ni categorías.

---

## 5. Panel de Administrador

Son 2 profesores con `es_admin = true` (definidos en `ADMIN_PHONES` al arrancar). Tienen acceso total.

### 5.1 Dashboard / Resumen
- Total de deportistas, inscritos pendientes, pagos vencidos, % asistencia.
- **Riesgo de deserción** (pestaña *Riesgo*): modelo de ML (regresión logística) que clasifica Alto/Medio/Bajo según asistencia, pagos y antigüedad. Solo admin.

### 5.2 Inscripciones
- Lista de inscripciones **Pendientes** → **Aprobar** o **Rechazar** (con motivo).
- Al aprobar: se genera matrícula y primera mensualidad.

### 5.3 Pagos
- Ver todos los pagos (matrícula/mensualidad) por deportista.
- **Verificar** comprobantes subidos por padres (Verificado/Rechazado).
- **Cobros por WhatsApp**: genera enlaces `wa.me` con plantilla editable para recordar pagos.

### 5.4 Deportistas
- Ver/Editar: categoría, dorsal, estado, cuota mensual.
- **Riesgo**: ver detalle del modelo de deserción por deportista.
- Exportar CSV (solo en web).

### 5.5 Profesores
- Crear/Editar/Desactivar profesores.
- Asignar categorías a cada profesor.

### 5.6 Catálogo (Categorías, Sedes, Horarios)
- **Categorías**: nombre, años de nacimiento (desde/hasta), género (mixto/femenino), profesor a cargo, orden de visualización.
- **Sedes**: nombre, descripción, superficie, dirección, enlace Google Maps, sede principal/alterna.
- **Horarios**: por categoría, sede, día (1=Lun..7=Dom), hora inicio/fin, jornada (mañana/tarde/todas).

### 5.7 Noticias y Galería
- **Noticias**: CRUD completo (título, slug, resumen, cuerpo, portada, publicado/no).
- **Galería**: Subir fotos/videos (título, pie, etiqueta, orden). Las fotos subidas desde la app aparecen aquí.
- **Ordenar galería** (drag-and-drop) y **Exportar CSV** (solo en web).

### 5.8 Avisos
- Publicar avisos globales o por categoría.
- Plantillas editables para: próximo pago, pago vencido, inscripción aprobada/rechazada, comprobante rechazado.

### 5.9 Ajustes y App Móvil
- **Datos del club**: tarifas, Nequi, WhatsApp, tienda de uniformes, política de datos (versión + texto).
- **Plantillas WhatsApp**: editar mensajes automáticos.
- **App móvil**: registrar nueva versión (número, build, URL del APK en GitHub Releases, notas, Android mínimo), **Publicar** y **Marcar como actual**. La web muestra botón de descarga, QR e instrucciones "Orígenes desconocidos".

---

## 6. App Móvil (Android)

### 6.1 Descarga
1. En la web: sección **"Descarga nuestra app"** → botón **Descargar APK** o escanea el **código QR**.
2. En Android: permite **"Instalar aplicaciones de orígenes desconocidos"** (Ajustes → Seguridad).
3. Instala el APK (`atletico-sucre-v1.1.0.apk` ~54 MB).

### 6.2 Funciones (mismo login que la web)
- **Padre**: Registro en 4 pasos con selector de dorsal, mis hijos (ficha, asistencia, pagos con cámara/WhatsApp, observaciones), inscribir otro hijo, mis datos, avisos.
- **Profesor**: Asistencia, categorías, ficha (salud, llamar emergencia, dorsal, observaciones), avisos.
- **Admin**: Resumen, inscripciones, pagos, cobros WhatsApp, deportistas (riesgo), profesores, catálogo, noticias, subir fotos a galería, avisos, ajustes, versiones app.

> La app se compila y firma **solo en GitHub Actions** (workflows `mobile-ci.yml` y `android-release.yml`). El keystore `atletico-release.jks` está en secrets de GitHub y en tu backup USB/Drive. **No compiles en local** (el Flutter de `D:\flutter` está comprometido).

---

## 7. Preguntas Frecuentes

**¿Puedo inscribir a más de un hijo?**
Sí, en el Paso 2 del registro (o luego en *Inscribir otro hijo*) añades varios. Cada uno elige su dorsal.

**¿Qué pasa si el dorsal que quiero ya no está?**
El sistema muestra solo los libres (1–100) en su categoría. Si otro padre lo tomó hace segundos, al enviar verás error 409 *"Ese número ya no está disponible, elige otro"* y la lista se recarga.

**¿Cómo pago la matrícula/mensualidad?**
Efectivo en la sede o **Nequi** al número configurado. Sube foto del comprobante en la web/app → admin verifica.

**¿Pierdo la plaza si no pago a tiempo?**
Sí. Estar al día es requisito para seguir entrenando. El admin puede marcar pagos vencidos y enviar recordatorios por WhatsApp.

**¿Cómo recupero mi contraseña?**
En login: *"¿Olvidaste tu contraseña?"* → ingresas tu celular → admin genera clave temporal → te llega por WhatsApp (`wa.me`) → entras y **debes cambiarla** (`must_change_password`).

**¿Mis datos están seguros?**
- Contraseñas con **bcrypt** (nunca texto plano).
- JWT en HttpOnly (web) / `flutter_secure_storage` (app).
- CORS solo a `localhost:4200` y dominio Vercel.
- Cabeceras CSP, HSTS, X-Frame-Options, `no-store` en rutas privadas.
- Datos de menores: solo padre, profesor de su categoría y admins. Ley 1581/2012.

---

## 8. Contacto y Soporte

- **WhatsApp del club**: +57 321 854 3957 (botón flotante en la web).
- **Uniformes**: Liga Mundial, Calle 24 # 6-91, Ipiales.
- **Presidente**: Norvey Alvarado Morales (Licencias A y C, FCF).
- **Demo / Sustentación**: Ver `docs/SUSTENTACION.md` (guion, preguntas, checklist).
- **Despertar Render (plan Free)**: `scripts\despertar.bat` (llama `/health` y verifica 4 pasos).

---

## 9. Referencias Técnicas (para desarrolladores)

- **Backend**: FastAPI, SQLAlchemy 2, PostgreSQL (Supabase pooler), PyJWT, bcrypt. Ver `backend/README.md`.
- **Frontend**: Angular 22, signals, standalone components, Reactive Forms, guards por rol. Ver `frontend/README.md`.
- **App**: Flutter 3.41.0, Riverpod, `flutter_secure_storage`. Ver `mobile/README.md` (sección "Firma del APK").
- **CI/CD**: GitHub Actions → Render (backend) + Vercel (frontend) + GitHub Releases (APK).
- **Modelo ML**: `backend/ml/` — `python -m ml.train` reproduce el modelo (semilla fija). Endpoint `GET /admin/risk`.

---
*Última actualización: v1.1.0 — diciembre 2026*