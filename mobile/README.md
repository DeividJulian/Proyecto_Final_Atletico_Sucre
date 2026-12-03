# App móvil: Club Atlético Sucre (Flutter)

App para **padres de familia, profesores y administradores**, con **un solo login**: cada cuenta entra con su celular
(WhatsApp) y contraseña, y la app abre el panel de su rol. Usa la misma API que la web (Render), así que las reglas
nunca se separan. **El APK se construye, se prueba y se firma en GitHub Actions**: Flutter no se usa en el PC.

## Qué hace

**Para todos:** ingresar con el celular, "¿Olvidaste tu contraseña?" por WhatsApp, crear contraseña cuando el club envió
una **clave temporal** y el aviso "Conectando con el servidor…" mientras Render despierta.

| Rol | Pestañas | Qué puede hacer |
|---|---|---|
| Padre | Mis hijos · Avisos · Mi cuenta | **Registro en 4 pasos** (acudiente, hijos con **selector de número de camiseta**, salud, autorización Ley 1581); ficha y horario de cada hijo, asistencia, pagos con **comprobante desde la cámara o la galería** o por WhatsApp, observaciones, foto del hijo, **inscribir otro hijo** y mis datos |
| Profesor | Asistencia · Categorías · Avisos · Mi cuenta | Planilla por entrenamiento, deportistas por categoría, ficha con salud y **llamar al contacto de emergencia**, dorsal (1–100, libre en la categoría) y posición, si está al día, observaciones y avisos que se comparten por WhatsApp |
| Admin | Inicio · Inscritos · Pagos · Cobros · Más | Resumen; aprobar o rechazar inscripciones y **avisar por WhatsApp**; verificar comprobantes y **registrar pagos recibidos** (Nequi por WhatsApp o efectivo); recordatorios de cobro por WhatsApp; en **Más**: deportistas, riesgo de deserción, profesores (cuenta y clave temporal por WhatsApp), categorías, sedes y horarios, noticias, **Galería: subir fotos**, avisos para todo el club, ajustes (tarifas, Nequi, plantillas de WhatsApp) y versiones de la app, tomar asistencia y mi cuenta |

**Quedan solo en la web:** exportar CSV (es un archivo para Excel en el computador) y ordenar o editar toda la galería
(en el celular solo se suben fotos nuevas y se eliminan).

**Número de camiseta:** al inscribir, la app pide a la API los números libres del 1 al 100 en la categoría que le
corresponde por fecha de nacimiento y sexo. Los hermanos del mismo formulario no pueden repetir número. Si otra familia
toma el número al mismo tiempo, la API responde 409 "Ese número ya no está disponible, elige otro" y la lista se recarga.

**Galería:** el admin toma la foto o la elige del celular. La app la reduce antes de subirla (máximo 1600 px, JPEG
calidad 82), con título y descripción opcionales y una etiqueta (club, femenino, torneos, eventos o una categoría). Se
publica de una vez en la galería del sitio.

## Arquitectura

```
lib/
├── main.dart / app.dart     arranque, tema, idioma es-CO y aviso "Conectando con el servidor…"
├── core/
│   ├── config.dart          URL de la API (Render en release; --dart-define=API_URL en debug) y de la web
│   ├── api_client.dart      HTTP + JWT + errores {"detail"} en español + tiempos de espera + multipart
│   ├── token_storage.dart   token en flutter_secure_storage (Keystore de Android, cifrado)
│   ├── server_status.dart   despierta Render y muestra el aviso mientras tanto
│   ├── router.dart          go_router: un shell por rol; cada rol solo abre sus rutas
│   ├── media.dart           cámara o galería, imagen reducida antes de subirla
│   ├── links.dart           enlaces wa.me, llamadas y compartir
│   ├── validators.dart, options.dart, labels.dart   mismas reglas y textos que el backend y la web
├── data/
│   ├── models/              SessionUser, Player, PlayerDetail, registro, tracking, staff (asistencia, categorías, avisos)
│   └── repositories/        Auth, Public, Family, Coach y Admin (patrón Repository)
├── features/
│   ├── auth/                ingresar, recuperar y crear contraseña
│   ├── registro/            registro en 4 pasos y campos compartidos (selector de camiseta)
│   ├── hijos/, avisos/, cuenta/   panel del padre
│   ├── profesor/            asistencia, categorías, ficha del deportista, avisos
│   └── admin/               resumen, inscripciones, pagos, cobros, riesgo, gestión, galería y CrudScreen (Factory)
└── ui/                      sistema de diseño Material 3: tokens, tema, componentes, formularios, responsive, shell
```

**Estado con Riverpod** (y no Provider), por tres razones:
- los proveedores no dependen del `BuildContext`, así que se prueban sin widgets y se reemplazan por datos falsos en
  las capturas;
- los errores de dependencias se detectan al compilar;
- `AsyncNotifier` y `FutureProvider` modelan "cargando / error / datos", con `autoDispose`.

## Construcción en la nube (GitHub Actions)

| Workflow | Cuándo corre | Qué hace |
|---|---|---|
| `.github/workflows/mobile-ci.yml` | En cada push que cambie `mobile/` | `flutter analyze`, `flutter test`, **capturas** de 27 pantallas en 6 tamaños (320 a 800 dp) y 2 tamaños de letra (artefacto `capturas-app`) y compila el APK |
| `.github/workflows/android-release.yml` | Al subir un tag `v1.1.0`, `v1.1.1`… | Lo anterior, más: firma con el keystore de los *secrets* y publica en **GitHub Releases** el APK universal, los APKs por procesador y sus SHA-256 |

Archivos de cada release (por ejemplo `v1.1.0`):

| Archivo | Para quién |
|---|---|
| `atletico-sucre-v1.1.0.apk` | **Universal**: cualquier Android. Es el que enlaza el sitio |
| `atletico-sucre-v1.1.0-arm64-v8a.apk` | Más liviano; casi todos los celulares desde 2017 |
| `atletico-sucre-v1.1.0-armeabi-v7a.apk` | Más liviano; celulares antiguos de 32 bits |
| `atletico-sucre-v1.1.0-x86_64.apk` | Emuladores y algunas tablets Intel |
| `atletico-sucre-v1.1.0.sha256` | Huellas SHA-256 de los cuatro |

> Los APKs por procesador llevan un número de versión interno más alto (Flutter le suma 1000, 2000 o 4000). Quien
> instale uno debe actualizar con la misma variante: Android no deja pasar a la universal sin desinstalar. Por eso el
> sitio siempre enlaza la universal.

- `applicationId`: `co.atleticosucre.app`. Nombre: **Atlético Sucre**. Ícono: el escudo (`flutter_launcher_icons`).
- Android 7.0 o superior (`minSdk 24`).
- La versión sale del tag (`v1.1.0` → `1.1.0`). El *build number* es el número de la ejecución del workflow.

## Firma del APK (una sola vez, sin Flutter en tu PC)

Android solo actualiza una app si la versión nueva está firmada con **la misma llave**. Si la pierdes, las familias
tendrán que desinstalar la app para instalar la siguiente versión. El keystore **nunca** va al repositorio (`.gitignore`
ignora `*.jks`, `*.keystore` y `key.properties`).

### 1. Instala Java (trae `keytool`)

En CMD:
```cmd
winget install EclipseAdoptium.Temurin.17.JDK
```
Cierra y vuelve a abrir CMD, y comprueba:
```cmd
keytool -help
```
Si dice que no lo encuentra, usa la ruta completa, por ejemplo
`"C:\Program Files\Eclipse Adoptium\jdk-17.0.13.11-hotspot\bin\keytool.exe"`. Revisa el nombre exacto de la carpeta en
`C:\Program Files\Eclipse Adoptium\`.

### 2. Crea el keystore FUERA del proyecto

```cmd
mkdir %USERPROFILE%\atletico-firma
cd /d %USERPROFILE%\atletico-firma
keytool -genkeypair -v -storetype PKCS12 -keystore atletico-sucre.jks -alias atletico-sucre -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Club Atletico Sucre, O=Club Atletico Sucre, L=Ipiales, ST=Narino, C=CO"
```
Te pide una contraseña dos veces. Usa una **larga** (16 o más caracteres) y guárdala en un gestor de contraseñas. Con
PKCS12 la contraseña de la llave es la misma que la del keystore.

### 3. Conviértelo a base64

```cmd
certutil -encode atletico-sucre.jks atletico-sucre.tmp
findstr /v CERTIFICATE atletico-sucre.tmp > atletico-sucre.b64
del atletico-sucre.tmp
```

### 4. Guárdalo como *secrets* en GitHub

En el repositorio: **Settings → Secrets and variables → Actions → New repository secret**. Crea estos cuatro:

| Nombre | Valor |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | el contenido de `atletico-sucre.b64`. Cópialo con `type atletico-sucre.b64 \| clip` y pégalo |
| `ANDROID_KEYSTORE_PASSWORD` | la contraseña del paso 2 |
| `ANDROID_KEY_ALIAS` | `atletico` (el alias del keystore) |
| `ANDROID_KEY_PASSWORD` | la misma contraseña del paso 2 |

Después borra el archivo de texto:
```cmd
del atletico-sucre.b64
```

### 5. Copia de seguridad (obligatoria)

- Guarda `atletico-sucre.jks` en **dos lugares**: una memoria USB y una carpeta privada en la nube (Google Drive o
  OneDrive). Nunca en el repositorio ni en un chat.
- Guarda la contraseña en un gestor de contraseñas, separada del archivo.
- Para comprobar la llave (te pide la contraseña):
  ```cmd
  keytool -list -v -keystore %USERPROFILE%\atletico-firma\atletico-sucre.jks
  ```
  La huella SHA-256 que muestra debe coincidir con la que imprime el paso "Mostrar el certificado" del workflow.

## Publicar una versión

Con los *secrets* creados y el código en `main`:
```cmd
cd /d D:\Users\User\Proyecto_Final_Atletico_Sucre
git checkout main
git pull
git tag v1.1.0
git push origin v1.1.0
```
Sigue el progreso en GitHub → **Actions → App móvil - publicar APK** (unos 10 minutos). Al terminar aparece en
**Releases**.

Después, en la web: **Admin → Ajustes y app → App móvil**:
- **Versión:** `1.1.0`.
- **Número de compilación:** el número de la ejecución de Actions.
- **URL del APK:** el enlace del APK **universal** (`atletico-sucre-vX.Y.Z.apk`, sin procesador en el nombre).
- **Android mínimo:** `7.0`.

Pulsa **Publicar** y luego **Marcar como actual**. La sección "Descarga nuestra app" del sitio mostrará el botón y el QR.

Para una versión nueva: sube `version:` en `pubspec.yaml` si quieres, haz commit y crea el tag siguiente (`v1.1.1`).

## Desarrollo local (opcional)

Solo si algún día tienes una instalación de Flutter **limpia** (descargada de flutter.dev):
```cmd
cd /d D:\Users\User\Proyecto_Final_Atletico_Sucre\mobile
flutter pub get
flutter test
flutter run --dart-define=API_URL=http://192.168.1.50:8000
```
