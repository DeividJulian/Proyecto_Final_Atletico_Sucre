# App móvil: Club Atlético Sucre (Flutter)

App para **padres de familia**. Usa la misma API del backend (Render). Profesores y administradores trabajan en la web.
**El APK se construye en GitHub Actions** (la nube), no en el PC.

## Qué hace

| Pantalla | Qué muestra |
|---|---|
| Ingresar | Celular (WhatsApp) + contraseña. "¿Olvidaste tu contraseña?" abre el WhatsApp del club |
| Crear contraseña | Aparece sola si el club envió una **clave temporal** (`must_change_password`) |
| Inscribe a tu hijo | Abre el formulario de 4 pasos de la **web** (ver la recomendación abajo) |
| Mis hijos | Tarjetas con estado de la inscripción y categoría; botón de **Avisos** arriba |
| Ficha del hijo | 4 pestañas: **Ficha y horario** (sede y horario de su jornada, datos de salud), **Asistencia** (porcentaje y registro), **Pagos** (estado, meses, pagos y **Enviar comprobante por WhatsApp**) y **Observaciones** del profesor |
| Avisos | Avisos del club y de las categorías de sus hijos |

**¿Por qué la inscripción abre la web?** El registro tiene 4 pasos, muchas validaciones y la autorización de la
Ley 1581 con su versión. Tenerlo en un solo lugar (la web, ya probada) evita duplicar el formulario y que las reglas se
separen. La familia se inscribe una sola vez; después usa la app todos los días.

## Arquitectura

```
lib/
├── main.dart / app.dart     arranque, tema, idioma es-CO y aviso "Conectando con el servidor…"
├── core/
│   ├── config.dart          URL de la API (Render en release; --dart-define=API_URL en debug) y de la web
│   ├── api_client.dart      HTTP + JWT + errores {"detail"} en español + tiempos de espera
│   ├── token_storage.dart   token en flutter_secure_storage (Keystore de Android, cifrado)
│   ├── server_status.dart   despierta Render y muestra el aviso mientras tanto
│   ├── router.dart          go_router: redirección según la sesión y la clave temporal
│   ├── links.dart           enlaces wa.me y de la web (url_launcher)
│   ├── validators.dart      mismas reglas y mensajes que el backend y la web
│   ├── labels.dart, theme.dart
├── data/
│   ├── models/              SessionUser, Player, PlayerDetail, tracking (asistencia, pagos, observaciones, avisos, club)
│   └── repositories/        AuthRepository, FamilyRepository (patrón Repository)
├── features/
│   ├── auth/                ingresar, recuperar contraseña, inscripción (web), crear contraseña
│   ├── hijos/               mis hijos, ficha con pestañas
│   └── avisos/
└── shared/widgets.dart      aviso de servidor, errores, etiquetas de estado, botón de WhatsApp
```

**Estado con Riverpod** (y no Provider), por tres razones:
- los proveedores no dependen del `BuildContext`, así que se prueban sin widgets;
- los errores de dependencias se detectan al compilar;
- `AsyncNotifier` y `FutureProvider` modelan "cargando / error / datos", con `autoDispose`.

## Construcción en la nube (GitHub Actions)

| Workflow | Cuándo corre | Qué hace |
|---|---|---|
| `.github/workflows/mobile-ci.yml` | En cada push que cambie `mobile/` | `flutter analyze`, `flutter test` y compila el APK, para comprobar que todo está bien |
| `.github/workflows/android-release.yml` | Al subir un tag `v1.0.0`, `v1.0.1`… | Lo anterior, más: firma el APK con el keystore de los *secrets* y lo publica en **GitHub Releases** con su SHA-256 |

Resultado: `https://github.com/<usuario>/<repo>/releases/download/v1.0.0/atletico-sucre-v1.0.0.apk`

- `applicationId`: `co.atleticosucre.app`. Nombre: **Atlético Sucre**. Ícono: el escudo (`flutter_launcher_icons`).
- Android 7.0 o superior (`minSdk 24`).
- La versión sale del tag (`v1.0.0` → `1.0.0`). El *build number* es el número de la ejecución del workflow.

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
git tag v1.0.0
git push origin v1.0.0
```
Sigue el progreso en GitHub → **Actions → App móvil - publicar APK** (unos 10 minutos). Al terminar aparece en
**Releases**.

Después, en la web: **Admin → Ajustes y app → App móvil**:
- **Versión:** `1.0.0`.
- **Número de compilación:** el número de la ejecución de Actions.
- **URL del APK:** el enlace del archivo `.apk` de la release.
- **Android mínimo:** `7.0`.

Pulsa **Publicar** y luego **Marcar como actual**. La sección "Descarga nuestra app" del sitio mostrará el botón y el QR.

Para una versión nueva: sube `version:` en `pubspec.yaml` si quieres, haz commit y crea el tag siguiente (`v1.0.1`).

## Desarrollo local (opcional)

Solo si algún día tienes una instalación de Flutter **limpia** (descargada de flutter.dev):
```cmd
cd /d D:\Users\User\Proyecto_Final_Atletico_Sucre\mobile
flutter pub get
flutter test
flutter run --dart-define=API_URL=http://192.168.1.50:8000
```
