# Plataforma Club Atlético Sucre

Plataforma web de la escuela de fútbol **Club Atlético Sucre**, "Embajadores del Sur" (Ipiales, Nariño), con:
- **Sitio público** con la información del club: categorías, horarios, sedes, cuerpo técnico, costos, galería y contacto.
- **Registro en línea** del padre de familia con uno o varios hijos. Cada inscripción queda pendiente hasta que la aprueba un administrador.
- **Todo por WhatsApp, sin correo:** cada cuenta entra con su **celular (WhatsApp) y contraseña**. Las inscripciones, los
  recordatorios de pago, los comprobantes, los avisos y la recuperación de contraseña van por enlaces `wa.me` con el mensaje
  listo (sin API de pago).
- **Panel del padre:** ficha y horario de cada hijo, asistencia, pagos ("Enviar comprobante por WhatsApp" o subirlo en la web),
  observaciones del profesor y avisos.
- **Panel del profesor:** planilla de asistencia por entrenamiento, fichas con datos de salud y emergencia, dorsal y posición, observaciones y avisos.
- **Panel del administrador:** inscripciones (con "Avisar por WhatsApp"), deportistas, pagos, **recordatorios por WhatsApp**,
  profesores, claves temporales, categorías y horarios, noticias, galería, ajustes con las plantillas de los mensajes y
  **riesgo de deserción** (modelo de aprendizaje automático).
- **App Android (Flutter) para los tres roles, con un solo login:** cada cuenta entra con su celular y la app abre su panel.
  - **Padre:** mis hijos, horario y sede, asistencia, pagos con comprobante desde la cámara o "Enviar comprobante por
    WhatsApp", observaciones, avisos, registro en 4 pasos, inscribir otro hijo (con el selector de número de camiseta)
    y mis datos.
  - **Profesor:** asistencia por entrenamiento, categorías y fichas (salud, llamar al contacto de emergencia, dorsal y
    posición, observaciones) y avisos que se comparten por WhatsApp.
  - **Administrador:** resumen, inscripciones, pagos (comprobantes y pagos recibidos), cobros por WhatsApp, deportistas,
    riesgo, profesores y claves temporales, categorías, sedes y horarios, noticias, **subir fotos a la galería**, avisos,
    ajustes y versiones de la app. Exportar CSV y ordenar o editar toda la galería quedan en la web.
  - El APK se construye, se prueba (con capturas en 6 tamaños de pantalla) y se firma en **GitHub Actions**, y se publica
    en GitHub Releases: un APK universal y uno por procesador (ver [mobile/README.md](mobile/README.md)).

> "Importa más el cómo se gana que el resultado."

## Producción

| Parte | URL |
|---|---|
| Web (Vercel) | https://proyecto-final-atletico-sucre.vercel.app |
| API (Render) | https://proyecto-final-atletico-sucre.onrender.com: documentación interactiva en [/docs](https://proyecto-final-atletico-sucre.onrender.com/docs) y estado en [/health](https://proyecto-final-atletico-sucre.onrender.com/health) |
| Base de datos | PostgreSQL en Supabase (Session pooler, puerto 5432), con RLS activado en todas las tablas |
| Archivos privados | Supabase Storage, bucket privado `atletico-sucre` (fotos y comprobantes) |
| APK Android | GitHub Releases (lo publica `.github/workflows/android-release.yml` al subir un tag `v1.1.0`): APK **universal** (el que enlaza el sitio en "Descarga nuestra app", con botón y QR) y APKs por procesador (arm64-v8a, armeabi-v7a, x86_64) |

> El plan gratis de Render se duerme tras 15 minutos sin uso y la primera visita tarda unos 50 s. Antes de una presentación
> corre `scripts\despertar.bat` (ver [Antes de presentar](#antes-de-presentar)).

## Arquitectura

```mermaid
flowchart LR
    subgraph Usuarios
        P[Padre de familia]
        C[Profesor]
        A[Administrador]
        V[Visitante]
    end

    subgraph Vercel["Vercel (CDN)"]
        W["Angular 22<br/>SPA standalone + signals<br/>CSP, HSTS, caché"]
    end

    subgraph Render["Render (plan gratis)"]
        API["FastAPI (Python 3.14)<br/>routers → services → repositories<br/>JWT + roles + AccessPolicy<br/>límite de intentos"]
        ML["Modelo de riesgo<br/>scikit-learn (carga diferida)"]
    end

    subgraph Supabase
        DB[("PostgreSQL<br/>Session pooler :5432<br/>RLS en todas las tablas")]
        ST[["Storage privado<br/>fotos y comprobantes"]]
    end

    WA["WhatsApp<br/>enlaces wa.me (sin API)"]

    V & P & C & A -->|HTTPS| W
    W -->|"REST + JWT (CORS solo Vercel y localhost:4200)"| API
    API -->|SQLAlchemy 2 + psycopg3| DB
    API -->|"service key (solo servidor)"| ST
    API -.->|URL firmada, 307| W
    API --> ML
    W -.->|"abre el chat con el mensaje listo"| WA
```

- **El navegador nunca habla con Supabase directamente.** Las fotos y los comprobantes se piden a la API: esta verifica
  quién los pide y responde con una redirección 307 a una URL firmada que vence en minutos.
- **La API es la única que tiene la `SUPABASE_SERVICE_KEY` y la `DATABASE_URL`.** RLS activado sin políticas bloquea el
  acceso por la API pública de Supabase.

## Modelo de datos

```mermaid
erDiagram
    users ||--o| guardians : "perfil de padre"
    users ||--o| coaches : "perfil de profesor"
    players ||--o{ reminder_logs : "recordatorios enviados"
    guardians ||--|{ players : "acudiente de"
    guardians ||--o{ data_consents : "autoriza (Ley 1581)"
    coaches ||--o{ categories : "dirige"
    categories ||--o{ players : agrupa
    categories ||--o{ training_sessions : "tiene horarios"
    venues ||--o{ training_sessions : "se entrena en"
    players ||--o{ attendance : registra
    training_sessions ||--o{ attendance : "planilla de"
    players ||--o{ payments : paga
    players ||--o{ performance_notes : "observaciones"
    categories ||--o{ announcements : "avisos (o generales)"
    users ||--o{ news : escribe
    users ||--o{ app_releases : publica

    users {
        int id PK
        string phone UK "+57XXXXXXXXXX: usuario para ingresar"
        string password_hash "bcrypt"
        enum role "parent | coach"
        bool is_admin "solo si role = coach (CHECK)"
        bool is_active
        bool must_change_password
    }
    guardians {
        int id PK
        int user_id FK
        string document_number UK
        string phone
        string relationship_to_player
    }
    players {
        int id PK
        int guardian_id FK
        int category_id FK
        string document_number UK
        date birth_date
        enum sex
        enum school_shift "define el turno de entrenamiento"
        string eps "salud: solo acudiente, su profesor y admin"
        string photo_key "Storage privado"
        enum enrollment_status "pending | approved | rejected | inactive"
        int monthly_fee
    }
    categories {
        int id PK
        string name
        int birth_year_from
        int birth_year_to
        enum gender "mixed | female"
        int coach_id FK
    }
    training_sessions {
        int id PK
        int category_id FK
        int venue_id FK
        int weekday
        time start_time
        enum shift "morning | afternoon | all"
    }
    attendance {
        int id PK
        int player_id FK
        int training_session_id FK
        date session_date
        enum status "present | absent | late | excused"
    }
    payments {
        int id PK
        int player_id FK
        enum concept "enrollment | monthly"
        int period_year
        int period_month
        int amount
        enum method "cash | nequi"
        string receipt_key "Storage privado"
        enum status "pending_verification | verified | rejected"
    }
    data_consents {
        int id PK
        int guardian_id FK
        enum consent_type "data_processing | image_use"
        string policy_version
        bool accepted
        datetime accepted_at
        string ip_address
    }
```

Otras tablas: `club_settings` (tarifas, día de pago, Nequi, WhatsApp, política de datos), `venues`, `gallery_items`,
`news`, `announcements`, `performance_notes`, `reminder_logs` (recordatorios marcados como "enviado hoy") y `app_releases`.
La columna `users.email` quedó opcional y oculta, solo para no perder datos de las cuentas antiguas.

## Stack

| Capa | Tecnología |
|---|---|
| Frontend | Angular 22 (componentes standalone, signals, control flow `@if/@for`), Vitest, locale `es-CO` |
| Backend | FastAPI, SQLAlchemy 2, Pydantic 2 (mensajes de validación en español), PyJWT, bcrypt, httpx |
| Base de datos | PostgreSQL (Supabase) por psycopg3; SQLite en desarrollo y pruebas |
| Archivos | Supabase Storage privado (en local, la carpeta `uploads/`) |
| Mensajes | WhatsApp con enlaces `wa.me` (plantillas editables en Ajustes; sin correo ni API de pago) |
| ML | scikit-learn 1.9.1 (regresión logística) y joblib |
| Pruebas | pytest (181), Vitest (41) y flutter test (en GitHub Actions) |
| Despliegue | Vercel (web), Render (API), Supabase (datos y archivos) |

## Patrones de diseño y POO

| Patrón | Archivo | Para qué |
|---|---|---|
| **Repository** | [backend/repositories/base.py](backend/repositories/base.py) (`AbstractRepository` → `SqlAlchemyRepository`), [people.py](backend/repositories/people.py), [catalog.py](backend/repositories/catalog.py), [tracking.py](backend/repositories/tracking.py) | Los servicios no escriben SQL; se puede cambiar la base o probar sin tocarlos |
| **Service Layer** | [backend/services/](backend/services/) (`AuthService`, `EnrollmentService`, `PaymentService`, `CoachingService`, `FamilyService`, `RiskService`…) | Las reglas del club viven en un solo lugar; los routers solo traducen HTTP |
| **Dependency Injection** | [backend/dependencies.py](backend/dependencies.py) con `Depends(...)` | Cada servicio recibe su sesión, estrategia y almacenamiento; las pruebas los reemplazan |
| **Strategy** | [services/category_strategy.py](backend/services/category_strategy.py) (`BirthYearRangeStrategy`, `AgeAtCutoffStrategy`), [services/payment_status.py](backend/services/payment_status.py) (`MonthlyDueDayPolicy`), [ml/predictor.py](backend/ml/predictor.py) | Cambiar la regla de categoría, de "al día" o el modelo de riesgo agregando una clase |
| **Factory** | [services/storage.py](backend/services/storage.py) `get_storage()`, `PlayerFactory` en [services/auth.py](backend/services/auth.py), `crud_router()` en [routers/crud.py](backend/routers/crud.py); en el frontend [shared/crud/](frontend/src/app/shared/crud/) | Crear el objeto correcto según la configuración y generar los CRUD con un solo molde |
| **Policy** | [backend/policies/ownership.py](backend/policies/ownership.py) (`AccessPolicy`) | En **cada** endpoint verifica que el deportista sea del padre o de una categoría del profesor; si no, 404 |
| **Unit of Work** | `AuthService.register_parent` en [services/auth.py](backend/services/auth.py) | El acudiente, sus hijos y las autorizaciones se guardan completos o no se guarda nada |
| **Template Method** | [services/messages.py](backend/services/messages.py) (`render`, `template_for`) | Los mensajes de WhatsApp tienen una plantilla editable en Ajustes y cada caso la llena con sus datos; una llave desconocida no rompe nada |
| **Singleton (diferido)** | `RiskModel.get()` en [ml/predictor.py](backend/ml/predictor.py) | El modelo se carga una sola vez, y solo la primera vez que se usa |
| **Guard / Interceptor** | [frontend/src/app/core/auth/](frontend/src/app/core/auth/) (`roleGuard`, `authInterceptor`) | Rutas por rol en el frontend; el JWT viaja solo hacia la API |

**POO:**
- **Herencia:** los repositorios heredan de `SqlAlchemyRepository`, los errores de dominio de `DomainError` y los modelos de `Base`.
- **Polimorfismo:** `CategoryStrategy`, `Mailer` y `Storage` son interfaces con varias implementaciones intercambiables.
- **Encapsulamiento:** las reglas viven dentro de los servicios.
- **Abstracción:** los servicios dependen de interfaces, no de Supabase.

## Seguridad

- **Contraseñas** con bcrypt. **Sesión** con JWT HS256 de 8 horas. El primer ingreso de un admin obliga a cambiar la contraseña.
- **Roles:** `parent` y `coach`, más `is_admin`. Máximo 2 administradores, creados solo desde `ADMIN_PHONES`. Un CHECK de la
  base impide que un padre sea admin.
- **Propiedad de los datos:** `AccessPolicy` responde **404, no 403**, cuando un padre pide un hijo ajeno, para no revelar
  que el registro existe. Las pruebas recorren **todas** las rutas privadas sin sesión (401) y con el rol equivocado (403).
- **Límite de intentos** ([services/rate_limit.py](backend/services/rate_limit.py)), con respuesta 429, mensaje en español y `Retry-After`:

  | Acción | Límite por celular | Límite por IP |
  |---|---|---|
  | Iniciar sesión | 5 intentos fallidos en 15 min (cuenta cualquier forma de escribir el número) | 20 en 15 min |
  | Registro | — | 10 por hora |

- **Recuperar la contraseña con el bot de WhatsApp (opcional):** el usuario envía `RECUPERAR <código>` al bot desde su
  propio WhatsApp. El webhook valida la firma de Meta y que el remitente sea el celular de la cuenta; la web o la app
  reciben un token de un solo uso. El bot no envía mensajes (gratis). Guía: [docs/WHATSAPP_BOT.md](docs/WHATSAPP_BOT.md).
- **Sin bot, recuperar la contraseña:** "¿Olvidaste tu contraseña?" abre el WhatsApp del club. Un admin pulsa
  **Generar clave temporal** (clave aleatoria de 10 caracteres, `must_change_password=true`) y se la envía por WhatsApp con
  el mensaje listo. La clave nueva se pide al entrar.

- **Archivos:** solo JPG, PNG o WEBP de hasta 5 MB. Se verifica la firma real de los bytes, no solo el tipo declarado, y se
  guardan con un nombre UUID generado en el servidor (el nombre del usuario se ignora). Se sirven solo después de verificar
  la propiedad.
- **Encabezados:**
  - **Vercel:** CSP estricta (`script-src 'self'` más el hash del único script inline), HSTS, `X-Frame-Options: DENY`,
    `nosniff`, `Referrer-Policy`, `Permissions-Policy` y COOP.
  - **API:** `nosniff`, `DENY`, CSP `default-src 'none'`, HSTS y `Cache-Control: no-store` en los datos personales.
- **CORS:** solo la URL de Vercel (`FRONTEND_ORIGIN`) y `http://localhost:4200`.
- **Base de datos:** RLS activado en todas las tablas públicas de Supabase.
- **Secretos:** solo en variables de entorno de Render y en el `.env` local, que git ignora. Se revisó el historial de git:
  no hay secretos.
- **Datos personales (Ley 1581 de 2012):**
  - La autorización de tratamiento es obligatoria y la de uso de imagen es opcional.
  - Cada aceptación se guarda con la versión del texto, la fecha y la IP (`data_consents`).
  - La salud de un deportista solo la ven su acudiente, el profesor de su categoría y los administradores.

## Endpoints por rol

Documentación completa y probable en [/docs](https://proyecto-final-atletico-sucre.onrender.com/docs). Todos los errores
tienen la forma `{"detail": "texto en español"}`.

<details>
<summary><b>Público (sin sesión)</b></summary>

| Método | Ruta | Qué hace |
|---|---|---|
| GET | `/public/club` | Tarifas, datos de pago, contacto y política de datos |
| GET | `/public/venues`, `/public/categories`, `/public/schedule`, `/public/coaches` | Sedes, categorías, horario semanal y cuerpo técnico |
| GET | `/public/news`, `/public/news/{slug}`, `/public/gallery` | Noticias y galería |
| GET | `/public/gallery/{id}/image` | Foto de la galería subida desde la app (sale del almacenamiento privado) |
| GET | `/public/jersey-numbers?birth_date=&sex=` o `?category_id=` | Números de camiseta libres (1 a 100) en la categoría; 120 consultas cada 15 min por IP |
| GET | `/app-release` | Versión actual del APK (`null` mientras no haya) |
| GET | `/health` | Estado del servidor |
| POST | `/auth/register` | Registro del padre con uno o varios hijos (una transacción). Su usuario es el celular del acudiente |
| POST | `/auth/login` | Iniciar sesión con `phone` (cualquier formato: `321 854 3957`, `+57…`) y contraseña |
| GET | `/auth/password/methods` | Si el bot de WhatsApp está activo |
| POST | `/auth/password/whatsapp-start`, `/whatsapp-status`, `/whatsapp-reset` | Recuperación verificada por WhatsApp (código, consulta cada 3 s y nueva contraseña) |
| GET / POST | `/webhooks/whatsapp` | Webhook de la WhatsApp Cloud API (verificación y mensajes firmados) |
</details>

<details>
<summary><b>Con sesión (cualquier rol)</b></summary>

| Método | Ruta | Qué hace |
|---|---|---|
| GET | `/auth/me` | Usuario de la sesión |
| POST | `/auth/password/change` | Cambiar la contraseña |
</details>

<details>
<summary><b>Padre (<code>/me</code>): solo sus hijos; un hijo ajeno da 404</b></summary>

| Método | Ruta | Qué hace |
|---|---|---|
| GET / PUT | `/me/guardian` | Mis datos de acudiente |
| GET / POST | `/me/players` | Mis hijos / inscribir otro hijo |
| GET / PUT | `/me/players/{id}` | Ficha con horario y sede / corregir datos (no dorsal ni posición) |
| GET / POST | `/me/players/{id}/photo` | Foto privada |
| GET | `/me/players/{id}/attendance` | Asistencia y porcentaje |
| GET / POST | `/me/players/{id}/payments` | Estado de cuenta / reportar un pago con comprobante |
| GET | `/me/payments/{id}/receipt` | Ver mi comprobante |
| GET | `/me/players/{id}/notes` | Observaciones del profesor visibles para el acudiente |
| GET | `/me/announcements` | Avisos generales y de las categorías de mis hijos |
</details>

<details>
<summary><b>Profesor (<code>/coach</code>): solo sus categorías; el admin también entra</b></summary>

| Método | Ruta | Qué hace |
|---|---|---|
| GET | `/coach/categories`, `/coach/categories/{id}/players` | Mis categorías y sus deportistas aprobados |
| GET | `/coach/players/{id}` | Ficha con salud y contacto de emergencia |
| PUT | `/coach/players/{id}/sports` | Asignar dorsal y posición |
| GET | `/coach/players/{id}/photo`, `/coach/players/{id}/payments` | Foto y si está al día |
| GET | `/coach/sessions?day=` | Mis entrenamientos de un día |
| GET / PUT | `/coach/sessions/{id}/attendance` | Planilla de asistencia (solo los del turno que corresponde) |
| GET / POST | `/coach/players/{id}/notes` | Observaciones de rendimiento |
| GET / POST / PUT / DELETE | `/coach/announcements` | Avisos a mis categorías |
</details>

<details>
<summary><b>Administrador (<code>/admin</code>)</b></summary>

| Método | Ruta | Qué hace |
|---|---|---|
| GET | `/admin/stats` | Estadísticas del resumen |
| GET | `/admin/risk` | Riesgo de deserción (modelo de demostración) |
| GET | `/admin/enrollments` | Inscripciones por estado |
| POST | `/admin/enrollments/{id}/approve`, `/reject` | Aprobar (categoría y cuota) o rechazar con motivo |
| GET | `/admin/enrollments/{id}/whatsapp` | Mensaje y enlace `wa.me` para avisar a la familia |
| GET | `/admin/reminders` | Recordatorios por WhatsApp: por vencer (3 días antes), vencidos y comprobantes rechazados |
| POST | `/admin/reminders/sent` | Marcar un recordatorio como "enviado hoy" |
| POST | `/admin/users/{id}/temporary-password` | Clave temporal para un padre o profesor, con el enlace de WhatsApp para enviarla |
| GET / PUT | `/admin/players`, `/admin/players/{id}` | Buscar y editar deportistas |
| GET | `/admin/guardians` | Buscar acudientes |
| GET / POST / PUT | `/admin/coaches`, `/admin/coaches/{id}` | Perfiles de profesores |
| POST | `/admin/coaches/{id}/account`, `/account/active` | Crear la cuenta del profesor (celular + contraseña) / activarla o desactivarla |
| PUT | `/admin/coaches/{id}/account/phone` | Cambiar el celular con el que entra el profesor |
| GET / POST | `/admin/payments` | Pagos con filtros / registrar un pago recibido por WhatsApp (Nequi) o en efectivo |
| POST | `/admin/payments/{id}/verify`, `/reject` | Verificar o rechazar un pago reportado |
| GET | `/admin/payments/{id}/receipt`, `/admin/payments/overdue`, `/admin/payments/export.csv` | Comprobante, mora con WhatsApp y exportar a Excel |
| POST / GET | `/admin/gallery/photo`, `/admin/gallery/recent` | Subir una foto a la galería (desde la app, ya comprimida) / últimas fotos |
| CRUD | `/admin/news`, `/admin/gallery`, `/admin/venues`, `/admin/categories`, `/admin/training-sessions` | Contenido y catálogo |
| GET / POST | `/admin/app-releases`, `/admin/app-releases/{id}/current` | Versiones del APK |
| GET / PUT | `/admin/settings` | Tarifas, día de pago, Nequi, WhatsApp, política de datos y plantillas de los mensajes |
</details>

## Cuentas de prueba

**Solo existen en desarrollo** (`ENVIRONMENT=development`): las crea `python seed.py` en tu PC. En producción el seed no crea
cuentas de prueba. Todas entran con **celular + contraseña**; los números son de ejemplo (no son líneas reales).
**Este README no tiene contraseñas:** están solo en tu `.env`.

| Rol | Celular para ingresar | Contraseña | Qué tiene |
|---|---|---|---|
| Profesor | `300 000 0010` | la de `SEED_PASSWORD` | Categorías 2014-2015 y 2016-2017 |
| Padre 1 | `300 000 0001` | la de `SEED_PASSWORD` | Mateo (2015, aprobado, buena asistencia) y Sofía (2017, Femenino, pendiente) |
| Padre 2 | `300 000 0002` | la de `SEED_PASSWORD` | Samuel (2014, aprobado hace 2 meses: aparece en **Recordatorios** con meses vencidos y un comprobante rechazado, y en riesgo alto). Sirve para probar que un padre no ve los hijos de otro |
| Admins | los celulares de `ADMIN_PHONES` | `ADMIN_PASSWORD_INICIAL` (en desarrollo, si está vacía, `SEED_PASSWORD`) | Se pide cambiarla en el primer ingreso |

En **producción** el administrador entra con su celular de `ADMIN_PHONES` y su propia contraseña. Para una demostración se
crea un profesor desde **Admin → Profesores → Crear cuenta** y un padre desde **Inscribe a tu hijo**.

## Cómo correrlo en local (CMD de Windows)

### Requisitos
- Python 3.14 (la misma versión de Render: `PYTHON_VERSION=3.14.7`)
- Node.js 22 y npm
- Git

### Backend (http://127.0.0.1:8000)

```cmd
cd /d D:\Users\User\Proyecto_Final_Atletico_Sucre\backend
py -3.14 -m venv .venv
.venv\Scripts\activate
pip install -r requirements-dev.txt
copy .env.example .env
notepad .env
python seed.py
uvicorn main:app --reload --port 8000
```

En `.env` completa al menos `ENVIRONMENT=development`, `ADMIN_PHONES`, `SEED_PASSWORD` y `SECRET_KEY`. Sin `DATABASE_URL`
se usa SQLite local.

> **Si ya tenías la base SQLite de antes del ingreso por celular**, la API se detiene con un mensaje que lo explica.
> Bórrala y créala de nuevo (son datos de prueba):
> ```cmd
> del atletico_sucre.db
> python seed.py
> ```

- Estado: http://127.0.0.1:8000/health
- Documentación: http://127.0.0.1:8000/docs (botón **Authorize**: pega el `access_token` del login)
- Pruebas (usan una SQLite temporal, nunca Supabase):
  ```cmd
  pytest
  ```

### Frontend (http://localhost:4200)

En **otra** ventana de CMD:

```cmd
cd /d D:\Users\User\Proyecto_Final_Atletico_Sucre\frontend
npm install
npm start
```

`npm start` usa `environment.development.ts`, que apunta a la API local. Otros comandos: `npm test` (Vitest) y
`npm run build` (salida en `dist\atletico-sucre-web\browser`).

### Estructura del monorepo

```
.
├── backend/                FastAPI → Render
│   ├── main.py             app, CORS, encabezados de seguridad, errores uniformes {"detail": "..."}
│   ├── config.py           todo desde variables de entorno
│   ├── models.py enums.py  entidades (tablas en inglés) y valores permitidos
│   ├── schemas.py          Pydantic: validación con mensajes en español
│   ├── security.py         bcrypt, JWT y require_parent / require_coach / require_admin
│   ├── dependencies.py     inyección de dependencias
│   ├── policies/           AccessPolicy
│   ├── repositories/       acceso a datos
│   ├── services/           reglas de negocio, límite de intentos, mensajes de WhatsApp, recordatorios y almacenamiento
│   ├── routers/            public, auth, parent (/me), coach, admin, crud
│   ├── ml/                 modelo de riesgo: features, datos sintéticos, entrenamiento y predicción
│   ├── seed.py migrations.py
│   └── tests/              pytest
├── frontend/               Angular 22 → Vercel
│   ├── src/app/core/       auth, API, modelos, estado
│   ├── src/app/shared/     componentes reutilizables (CRUD, formularios, confirmación…)
│   ├── src/app/pages/      public, auth, padre, profesor, admin
│   └── vercel.json         build, rewrites SPA, caché y encabezados de seguridad
├── mobile/                 Flutter (Riverpod): app de padres; el APK se construye en GitHub Actions
├── .github/workflows/      mobile-ci.yml (pruebas en cada push de mobile/) y android-release.yml (APK firmado)
├── scripts/despertar.bat   despierta Render y revisa producción antes de presentar
├── docs/SUSTENTACION.md    guion de la presentación y preguntas probables
└── CLAUDE.md               contexto y reglas del proyecto
```

## Despliegue

### Backend en Render
- Blueprint en `backend/render.yaml` (`rootDir: backend`, `healthCheckPath: /health`, `PYTHON_VERSION=3.14.7`).
- Variables que se ingresan en el panel de Render:
  - `DATABASE_URL` (**Session pooler** de Supabase, puerto 5432)
  - `SECRET_KEY`
  - `ENVIRONMENT=production`
  - `ADMIN_PHONES` (celulares de los 2 admins, separados por coma) y `ADMIN_PASSWORD_INICIAL` (mínimo 10 caracteres; sin
    ella el servidor no arranca)
  - `FRONTEND_ORIGIN` (URL de Vercel sin `/` al final)
  - `SUPABASE_URL`, `SUPABASE_SERVICE_KEY` y `STORAGE_BACKEND=supabase`
  - Opcionales (bot de recuperación): `WHATSAPP_VERIFY_TOKEN`, `WHATSAPP_APP_SECRET` y `WHATSAPP_BOT_NUMBER`
    ([docs/WHATSAPP_BOT.md](docs/WHATSAPP_BOT.md))
- **Si un admin no puede entrar:** desde tu PC, con la `DATABASE_URL` de producción:
  `python -m scripts.reset_admin` (pide el celular y la contraseña nueva sin mostrarla).
- Cada push a `main` despliega solo.
- **Datos iniciales** (sedes, categorías y horarios; sin cuentas de prueba): ejecuta `python seed.py` una vez desde tu PC, con
  `ENVIRONMENT=production` y la `DATABASE_URL` del Session pooler en el `.env`.

### Frontend en Vercel
- Proyecto único (no "Services"): Root Directory `frontend`, Framework Preset **Other**.
- `frontend/vercel.json` define:
  - instalación (`npm ci`) y build (`npm run build`, más la verificación de la CSP);
  - la salida (`dist/atletico-sucre-web/browser`);
  - el rewrite de todas las rutas a `index.html`, para que `/padre` o `/admin` no den 404 al recargar;
  - la caché y los encabezados de seguridad.
- Node `22.x` (en `package.json`). Cada push a `main` despliega solo.
- Las URL de vista previa de Vercel no están autorizadas por CORS, a propósito.

### Antes de presentar
Corre el script **10 minutos antes** de la presentación (Render tarda hasta 1 minuto en despertar y se vuelve a dormir tras
15 minutos sin uso):

```cmd
cd /d D:\Users\User\Proyecto_Final_Atletico_Sucre
scripts\despertar.bat
```

Revisa la API (`/health` y `/public/categories`) y el sitio de Vercel, y muestra OK o ERROR en cada paso. Deja la página
abierta en el navegador para que Render no se vuelva a dormir.

## Mantener el servicio activo

El plan gratis de Render duerme el servicio tras 15 minutos sin visitas, y la primera visita tarda unos 50 s. Para
evitarlo, un monitor externo visita `/health` cada 10 minutos.

**Configurar [cron-job.org](https://cron-job.org)** (gratis):
1. Crea una cuenta y pulsa **Create cronjob**.
2. URL: `https://proyecto-final-atletico-sucre.onrender.com/health`.
3. Cada **10 minutos**, método **GET** (también acepta HEAD).
4. Guarda. En "History" debe verse 200 en cada ejecución.

**Por qué no molesta:**
- `/health` responde sin consultar la base en cada visita. Solo hace un `SELECT 1` cada 6 horas, que además evita que
  Supabase pause el proyecto por inactividad.
- No llena los logs: ni la app ni uvicorn registran cada visita, y la app escribe un resumen por hora
  ("Health: N visitas en la última hora").
- No cuenta para el límite de intentos.

**El límite de 750 horas:** el plan gratis de Render da **750 horas de instancia al mes por workspace**, compartidas
entre todos los servicios gratis de esa cuenta. Un solo servicio despierto todo el mes usa unas 720-744 horas, así que
cabe. **Si en el mismo workspace hay otro servicio gratis despierto, se agotan antes de fin de mes** y Render suspende
los servicios gratis hasta el mes siguiente. Además, el plan gratis se reinicia con cada deploy y tiene 512 MB de RAM.

**Alternativa:** el plan **Starter** de Render (unos 7 USD al mes por servicio) no se duerme ni usa esas horas. Con él
ya no hace falta el monitor.

La web y la app conservan el aviso **"Conectando con el servidor…"** por si el servicio se duerme de todas formas.

## Número de camiseta

- Al inscribir a cada hijo, en la web o la app, el acudiente elige el número **entre los disponibles del 1 al 100**.
- **Es único por categoría:** la lista se calcula para la categoría que le corresponde por fecha de nacimiento y
  sexo, y se actualiza si estos cambian.
- **Libres:** los números de deportistas **pendientes o aprobados** no se ofrecen; al rechazar o desactivar a un
  deportista, su número queda libre.
- **Dos reglas lo protegen:**
  - el servicio lo valida al guardar ([services/jerseys.py](backend/services/jerseys.py));
  - un **índice único parcial** en la base (`uq_players_category_jersey_active`) detiene a dos familias que elijan el
    mismo número al mismo tiempo. La segunda recibe 409 "Ese número ya no está disponible, elige otro" y la lista se
    recarga.
- **Hermanos en el mismo formulario:** no pueden repetir número si quedan en la misma categoría.
- **Cambios del club:** el admin y el profesor pueden cambiar el número, con la misma validación. Si el admin pasa a un
  deportista a una categoría donde su número está ocupado, se le pide elegir otro.
- **Migración en producción:** cambia el rango a 1–100, deja el número al deportista más antiguo si había repetidos y
  crea el índice.

## Modelo de riesgo de deserción (Fase 8)

Estima qué deportistas **aprobados** podrían abandonar el club, para que el admin hable a tiempo con la familia
(panel admin → **Riesgo de deserción**, `GET /admin/risk`, solo administradores).

> **Modelo de demostración.** El club aún no tiene historial de deserciones, así que el modelo se entrenó con
> **2000 deportistas sintéticos** generados con reglas documentadas y semilla fija ([backend/ml/synthetic.py](backend/ml/synthetic.py)).
> Es una alerta para conversar, no una decisión. Se reentrena con datos reales cuando el club los tenga.

- **Variables** ([backend/ml/features.py](backend/ml/features.py)), calculadas desde la base:
  - asistencia de los últimos 30 y 60 días;
  - faltas seguidas recientes;
  - meses en mora y pagos rechazados;
  - meses de antigüedad y edad;
  - jornada de entrenamiento y colegio de jornada única.

  Sin asistencia registrada se usa un valor neutro (75 %).
- **Comparación** (validación cruzada estratificada de 5 particiones; detalle en [backend/ml/REPORT.md](backend/ml/REPORT.md)):

  | Modelo | Accuracy | Precision | Recall | F1 | ROC-AUC |
  |---|---|---|---|---|---|
  | **Regresión logística (elegida)** | 0,847 | 0,702 | **0,791** | 0,743 | **0,899** |
  | Random forest | 0,843 | 0,695 | 0,776 | 0,733 | 0,889 |

  Se elige por **recall**: es peor no detectar a un niño en riesgo que dar una falsa alarma. Ambos modelos usan
  `class_weight="balanced"`.
- **Niveles:** bajo por debajo de 35 %, medio de 35 % a 65 %, alto desde 65 %.
- **Explicación por deportista:** cada variable se reemplaza por el valor típico de quienes se quedan y se mide cuánto baja
  el riesgo (en log-odds). Se muestran los 2 o 3 factores que más pesan, y un botón abre WhatsApp con un mensaje amable
  para el acudiente.
- **Memoria en Render:** scikit-learn se importa solo la primera vez que se abre el panel. La API usa unos 93 MB, y unos
  176 MB con el modelo cargado, de un límite de 512 MB. El modelo pesa 2 KB (`backend/ml/model.joblib`).
- **Reentrenar** (CMD):
  ```cmd
  cd /d D:\Users\User\Proyecto_Final_Atletico_Sucre\backend
  .venv\Scripts\activate
  python -m ml.train
  ```
  Para usar datos reales, reemplaza `generate()` de `ml/synthetic.py` por una consulta de los deportistas que se retiraron y
  los que siguen, con las mismas variables de `ml/features.py`.

## Calidad

- **Pruebas:**
  - **Backend (pytest, 200):** número de camiseta (incluida la carrera entre dos familias), galería desde la app, `/health` liviano, recuperación por WhatsApp (firma, remitente, código de un solo uso), acceso del admin, registro e ingreso por celular, claves temporales, recordatorios y mensajes de WhatsApp, roles, aislamiento entre familias, pagos, asistencia por turno, riesgo, límite de
    intentos, validación de archivos, encabezados y CORS, más una prueba automática por cada ruta privada.
  - **Frontend (Vitest, 47):** selector de número de camiseta, recuperación por WhatsApp con consulta cada 3 s, formularios, guards, interceptor, paneles, riesgo, recordatorios y enlaces de WhatsApp.
  - **App (flutter test):** modelos, validaciones, registro, profesor y admin, más **324 capturas** (27 pantallas de
    los tres roles × 6 tamaños × 2 tamaños de letra) que también fallan si algo se desborda. Se ven en el artefacto
    `capturas-app` de cada ejecución de "App móvil - pruebas".
- **Accesibilidad:** las 23 páginas se revisaron con axe-core a 360, 768 y 1280 px. Tienen 0 violaciones, sin scroll
  horizontal, con etiquetas en todos los campos, foco visible, navegación con teclado y enlace "Saltar al contenido".
- **Lighthouse en producción:** ver la tabla en [docs/SUSTENTACION.md](docs/SUSTENTACION.md#lighthouse).

## Estado de las fases

| Fase | Estado |
|---|---|
| 0. Análisis y diseño | Lista |
| 1-3. Backend, base de datos y despliegue en Render | Lista |
| 4-5. Sitio público, registro y paneles de padre, profesor y admin | Lista |
| 6. Producción en Vercel y Supabase Storage | Lista |
| 7. App móvil Flutter | Lista: paneles de padre, profesor y admin con un solo login; v1.1.0 publicada en GitHub Releases (universal + por procesador), firmada en GitHub Actions |
| 8. Modelo de riesgo de deserción | Lista (con datos sintéticos) |
| 9. Revisión final: pruebas, seguridad, accesibilidad, Lighthouse y documentación | Lista |
