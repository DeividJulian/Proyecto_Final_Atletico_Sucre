# Mejoras Propuestas — Club Atlético Sucre

> Análisis del proyecto y propuestas de mejora priorizadas. Cada mejora incluye: descripción, esfuerzo estimado, impacto y riesgo.

---

## Resumen del Estado Actual

| Componente | Estado | Observaciones |
|------------|--------|---------------|
| Backend (FastAPI) | ✅ Producción | Render Free, 200 tests passing |
| Frontend (Angular 22) | ✅ Producción | Vercel, build OK, CSP OK |
| App Móvil (Flutter 3.41) | ✅ v1.1.0 compilada | GitHub Actions, APK firmado en secrets |
| Base de Datos (Supabase) | ✅ 17 tablas + RLS | Session pooler puerto 5432 |
| Modelo ML (deserción) | ✅ v1.0 | Regresión logística, endpoint `/admin/risk` |
| CI/CD | ✅ Funcionando | GitHub Actions → Render + Vercel + Releases |
| Documentación | ✅ Completa | README, SUSTENTACION.md, GUIA_USUARIO.md |

---

## Mejoras Prioritarias (Alto Impacto / Bajo Riesgo)

### 1. Publicar v1.1.0 de la App Móvil
**Descripción**: La v1.1.0 está compilada pero no publicada. Incluye: galería en app (subir foto, lista, borrado), selector de dorsal, CSV solo en web.
**Pasos**:
1. Ejecutar workflow `android-release.yml` con tag `v1.1.0`.
2. En Admin → Ajustes y app → App móvil: **Publicar** y **Marcar como actual**.
3. Verificar en web: sección "Descarga nuestra app" muestra botón, QR, versión 1.1.0.
4. Instalar APK en celular real (sobre v1.0.0) y probar 3 roles.
**Esfuerzo**: 30 min | **Impacto**: Alto | **Riesgo**: Bajo

### 2. Backup Automático de Base de Datos (Supabase)
**Descripción**: El plan gratis de Supabase pausa el proyecto tras 7 días de inactividad. No hay backup automático configurado.
**Propuesta**: Configurar **Point-in-Time Recovery (PITR)** o script diario que haga `pg_dump` a bucket Supabase Storage / GitHub Artifacts.
**Esfuerzo**: 1 h | **Impacto**: Crítico (prevención de pérdida de datos) | **Riesgo**: Bajo

### 3. Monitoreo de Horas Render Free
**Descripción**: Plan Free = 750 h/mes. Se esperan ~706 h a fin de mes. Si se agotan, el servicio se duerme y el keep-alive falla.
**Propuesta**: Añadir alerta en cron-job.org (ya configurado) que avise por email si `/health` falla 3 veces seguidas. Documentar en README el procedimiento de "despertar manual" (`scripts\despertar.bat`).
**Esfuerzo**: 15 min | **Impacto**: Alto (disponibilidad) | **Riesgo**: Bajo

### 4. Validación de Archivos Subidos (Frontend + Backend)
**Descripción**: Actualmente se validan tamaño (5 MB) y tipo (jpeg/png/webp) solo en backend. El frontend no previene selección de archivos inválidos.
**Propuesta**: En `gallery` y `payments` (comprobantes), añadir validación client-side: `accept="image/jpeg,image/png,image/webp"` y check de tamaño antes de subir. Mostrar error amigable.
**Esfuerzo**: 1 h | **Impacto**: Medio (UX) | **Riesgo**: Bajo

### 5. Paginación en Listados Grandes (Admin)
**Descripción**: Endpoints `/admin/players`, `/admin/payments`, `/admin/enrollments` devuelven todo sin paginar. Con >500 deportistas la respuesta se vuelve lenta.
**Propuesta**: Añadir `skip`/`limit` (o `page`/`size`) en backend y frontend. Mantener compatibilidad con exports CSV (sin paginar).
**Esfuerzo**: 2 h | **Impacto**: Medio (rendimiento) | **Riesgo**: Bajo

---

## Mejoras de Seguridad (Media Prioridad)

### 6. Rate Limiting en Endpoints de Escritura
**Descripción**: Solo `/public/jersey-numbers` y `/auth/login` tienen rate limiting. Endpoints como `/admin/players`, `/admin/payments`, `/auth/register` no.
**Propuesta**: Aplicar `limiter` (ya existe en `services/rate_limit.py`) a todos los endpoints POST/PUT/DELETE de admin y coach. Usar buckets por usuario (JWT sub) en lugar de IP.
**Esfuerzo**: 2 h | **Impacto**: Alto (seguridad) | **Riesgo**: Medio (probar bien)

### 7. Auditoría de Acciones Críticas (Admin)
**Descripción**: No hay log de quién aprobó/rechazó inscripciones, verificó pagos, cambió categorías o borró noticias.
**Propuesta**: Tabla `audit_logs` (id, user_id, action, entity, entity_id, old_value, new_value, ip, created_at). Middleware en routers admin/coach que registre antes/después.
**Esfuerzo**: 3 h | **Impacto**: Alto (trazabilidad) | **Riesgo**: Bajo

### 8. Expiración de Contraseñas Temporales
**Descripción**: La contraseña temporal que genera el admin no tiene TTL. Si el enlace WhatsApp se filtra, sigue funcionando.
**Propuesta**: Añadir `password_expires_at` en `users`. Al generar temporal, poner 24 h. En login, si expiró → 401 con mensaje "Clave temporal expirada, pide una nueva al admin".
**Esfuerzo**: 1 h | **Impacto**: Medio (seguridad) | **Riesgo**: Bajo

---

## Mejoras de UX / Funcionales (Media Prioridad)

### 9. Notificaciones Push (App Móvil)
**Descripción**: La app solo muestra avisos al abrirla. No hay push nativo.
**Propuesta**: Integrar **Firebase Cloud Messaging (FCM)**. Backend guarda `fcm_token` por dispositivo. Al publicar aviso (admin/coach), enviar push a tokens de los padres afectados. Requiere `google-services.json` en Android y configuración en Render.
**Esfuerzo**: 8 h | **Impacto**: Alto (engagement) | **Riesgo**: Medio (configuración FCM)

### 10. Dashboard de Padre con Resumen Visual
**Descripción**: El panel de padre muestra tarjetas por hijo pero no un resumen global (próximos pagos, asistencias de la semana, avisos sin leer).
**Propuesta**: Añadir widget superior con: "Próximo pago: $X en Y días", "Asistencia esta semana: 3/4", "Avisos nuevos: 2". Endpoint `/parent/dashboard` que agrupe esto.
**Esfuerzo**: 3 h | **Impacto**: Medio (UX) | **Riesgo**: Bajo

### 11. Filtros Avanzados en Listados Admin
**Descripción**: Listados de jugadores/pagos/inscripciones solo tienen búsqueda por texto. No se puede filtrar por categoría, estado, rango de fechas.
**Propuesta**: Añadir query params `category_id`, `status`, `from`, `to` en endpoints `/admin/players`, `/admin/payments`, `/admin/enrollments`. UI: barra de filtros colapsable.
**Esfuerzo**: 3 h | **Impacto**: Alto (productividad admin) | **Riesgo**: Bajo

### 12. Modo Oscuro (Web + App)
**Descripción**: Solo tema claro. En móviles con OLED y uso nocturno, el modo oscuro ahorra batería y reduce fatiga visual.
**Propuesta**: CSS variables ya soportan colores. Añadir `prefers-color-scheme: dark` override y toggle en header (web) / ajustes (app). Guardar preferencia en `localStorage` / `shared_preferences`.
**Esfuerzo**: 2 h | **Impacto**: Medio (UX) | **Riesgo**: Bajo

---

## Mejoras Técnicas / Deuda Técnica (Baja Prioridad)

### 13. Tests Frontend (Vitest + Angular Testing)
**Descripción**: Los tests frontend fallan por configuración de vitest + Angular 22 (JIT compiler). No hay CI para frontend.
**Propuesta**: Migrar a **Jest + @angular-builders/jest** o configurar vitest con `@angular/compiler` y `testEnvironment: 'jsdom'`. Añadir job en `.github/workflows/frontend-ci.yml`.
**Esfuerzo**: 4 h | **Impacto**: Medio (calidad) | **Riesgo**: Medio

### 14. APK por Arquitectura (Split APKs) como Default
**Descripción**: El workflow ya genera APKs por ABI (arm64, armv7, x86_64) pero la web usa el universal (~54 MB). Los splits son ~18 MB cada uno.
**Propuesta**: En `admin-settings`, permitir elegir "APK universal" o "APK por arquitectura" como versión actual. La web muestra la elegida. Requiere lógica en `AppRelease` para saber qué URL servir.
**Esfuerzo**: 2 h | **Impacto**: Medio (tamaño descarga) | **Riesgo**: Bajo

### 15. Internacionalización (i18n) Preparada
**Descripción**: Textos hardcodeados en español. Si el club crece a otras regiones, se necesita i18n.
**Propuesta**: Web: `@angular/localize` + `extract-i18n`. App: `intl` + `flutter_localizations` + archivos ARB. Extraer strings a `messages.xlf` / `app_en.arb`, `app_es.arb`.
**Esfuerzo**: 6 h | **Impacto**: Bajo (futuro) | **Riesgo**: Bajo

### 16. Métricas de Rendimiento (Web Vitals)
**Descripción**: No hay recolección de LCP, CLS, FID, TTFB en producción.
**Propuesta**: Añadir `web-vitals` library en `main.ts`, enviar a endpoint `/analytics/vitals` (backend guarda en tabla simple). Dashboard en admin con gráficos semanales.
**Esfuerzo**: 2 h | **Impacto**: Bajo (observabilidad) | **Riesgo**: Bajo

---

## Mejoras Opcionales / Futuras (Baja Prioridad)

| # | Mejora | Esfuerzo | Impacto | Comentario |
|---|--------|----------|---------|------------|
| 17 | **WhatsApp Bot (Parte B)** | 20 h | Alto | Requiere SIM dedicado, Meta Business, webhook verificado. Automatiza recuperación de contraseña y recordatorios. |
| 18 | **PWA (Progressive Web App)** | 4 h | Medio | `ng add @angular/pwa` + service worker. Permite instalar web como app sin APK. |
| 19 | **Chat Interno (Padres ↔ Coach)** | 12 h | Medio | WebSocket o polling. Solo dentro de la plataforma, no WhatsApp. |
| 20 | **Calendario de Entrenamientos (iCal/Google Cal)** | 3 h | Bajo | Exportar horarios a `.ics` para que padres añadan a su calendario. |
| 21 | **Firma Digital de Autorizaciones** | 6 h | Bajo | Canvas para firma del padre en registro (Ley 1581). PDF generado y guardado. |
| 22 | **Multisede con Mapa Interactivo** | 4 h | Bajo | Leaflet/MapLibre en web para mostrar sedes con marcadores y rutas. |

---

## Plan de Acción Recomendado (Próximas 2 Semanas)

| Semana | Tareas |
|--------|--------|
| **1** | 1. Publicar v1.1.0 app → 2. Backup Supabase → 3. Alerta cron-job.org → 4. Validación client-side archivos |
| **2** | 5. Paginación admin → 6. Rate limiting escritura → 7. Auditoría admin → 8. Expiración clave temporal |

---

## Cómo Probar Cada Mejora

| Mejora | Comando / Verificación |
|--------|------------------------|
| v1.1.0 app | `gh workflow run android-release.yml -f tag=v1.1.0` → instalar APK → login 3 roles |
| Backup Supabase | `pg_dump $DATABASE_URL \| gzip > backup_$(date +%F).sql.gz` → restaurar en staging |
| Rate limiting | `for i in {1..10}; do curl -X POST /admin/players ...; done` → 429 tras límite |
| Auditoría | Aprobar inscripción → `SELECT * FROM audit_logs WHERE action='approve_enrollment';` |
| Paginación | `curl "/admin/players?page=1&size=20"` → `total`, `items[]` en respuesta |

---

## Notas de Implementación

- **Commits pequeños**: Cada mejora en su rama (`feat/backup-supabase`, `fix/rate-limiting`, etc.) con PR y review.
- **Tests**: Añadir test unitario/integración para cada cambio en backend (`tests/test_*.py`).
- **Rollback**: Documentar en cada PR cómo revertir (ej. `git revert`, `gh release delete`, `Render rollback deploy`).
- **Secrets**: Nunca commitear claves. Usar `gh secret set` y `.env.example` actualizado.

---
*Documento generado: diciembre 2026 — v1.1.0*