# Bot de recuperación de contraseña por WhatsApp

**Verificación inversa:** el usuario le escribe al bot del club `RECUPERAR <código>` desde su propio WhatsApp. WhatsApp
le avisa a la API (webhook) quién mandó el mensaje y, si ese número es el celular de la cuenta, la web o la app piden la
nueva contraseña. **El bot nunca envía mensajes**, por eso no tiene costo.

Mientras las tres variables `WHATSAPP_*` no estén en Render, todo sigue como antes: "¿Olvidaste tu contraseña?" lleva
al WhatsApp del club y un admin envía una clave temporal. Nada falla.

## Cómo funciona

```mermaid
sequenceDiagram
    participant U as Usuario (web o app)
    participant API as API (Render)
    participant WA as WhatsApp del usuario
    participant M as Meta (WhatsApp Cloud API)
    U->>API: POST /auth/password/whatsapp-start {celular}
    API-->>U: código de 6 dígitos (10 min) + enlace wa.me/<bot>?text=RECUPERAR 123456
    U->>WA: abre el chat del bot con el texto listo y lo envía
    WA->>M: mensaje al número del bot
    M->>API: POST /webhooks/whatsapp (firmado con el App Secret)
    API->>API: firma OK + código activo + remitente = celular de la cuenta → verificado
    loop cada 3 s
        U->>API: POST /auth/password/whatsapp-status
    end
    API-->>U: verified + token de un solo uso (10 min)
    U->>API: POST /auth/password/whatsapp-reset {token, nueva contraseña}
```

**Seguridad:**
- **Datos guardados como hash:** el código, el identificador de consulta y el token se guardan solo así (HMAC o SHA-256).
- **Firma:** el webhook rechaza con 401 cualquier llamada sin una firma `X-Hub-Signature-256` válida.
- **Remitente:** un código enviado desde otro número no sirve, y tras 5 intentos con remitente equivocado el código se anula.
- **Celulares sin cuenta:** reciben la misma respuesta, así que el sistema no revela qué números tienen cuenta.
- **Límites:** 3 códigos por celular y 10 por IP cada hora; también hay límites para la consulta de estado y para el cambio de contraseña.
- **Log:** solo registra el número interno de la solicitud, nunca celulares ni códigos.

## Paso a paso en Meta for Developers

### 1. Cuenta y portafolio
1. Entra a https://business.facebook.com con tu Facebook y crea un **portafolio comercial** ("Club Atlético Sucre").
2. Entra a https://developers.facebook.com y regístrate como desarrollador con la misma cuenta.

### 2. Crear la app
1. **Mis apps → Crear app**.
2. Caso de uso: **Conectarte con los clientes a través de WhatsApp**. Tipo: **Negocio**. Elige el portafolio del club.
3. En el panel de la app, abre **WhatsApp → Configuración de la API**. Meta te da un **número de prueba gratis**, que
   sirve para probar todo hoy.

### 3. El número del bot
- **Para probar:** usa el número de prueba que muestra "Configuración de la API" (en la sección "De").
- **Para producción:** **Agregar número de teléfono**. Debe ser una línea que **no** esté registrada en la app de
  WhatsApp; si lo está, primero borra esa cuenta de WhatsApp. Verifícala con el código por SMS o llamada y espera la
  aprobación del nombre visible ("Club Atlético Sucre").
- `WHATSAPP_BOT_NUMBER` = ese número con indicativo y solo dígitos, por ejemplo `573001112233`.

### 4. Las dos claves
1. **App Secret:** en la app, **Configuración de la app → Básica → Clave secreta de la app → Mostrar**. Ese valor es
   `WHATSAPP_APP_SECRET`. No lo compartas: con él se firman los mensajes.
2. **Verify token:** inventa uno largo. En CMD:
   ```cmd
   python -c "import secrets; print(secrets.token_urlsafe(32))"
   ```
   Ese valor es `WHATSAPP_VERIFY_TOKEN`.

### 5. Variables en Render (antes del webhook)
En Render → **Environment**, agrega:

| Variable | Valor |
|---|---|
| `WHATSAPP_VERIFY_TOKEN` | el del paso 4.2 |
| `WHATSAPP_APP_SECRET` | el del paso 4.1 |
| `WHATSAPP_BOT_NUMBER` | `57…` (solo dígitos) |

Guarda y despliega. Comprueba que la verificación esté activa, sin sesión:
https://proyecto-final-atletico-sucre.onrender.com/auth/password/methods debe responder `{"whatsapp_bot":true}`.

### 6. Configurar el webhook
1. Corre `scripts\despertar.bat`. Meta espera poco tiempo y Render dormido tarda unos 50 s.
2. En la app de Meta: **WhatsApp → Configuración → Webhook → Editar**:
   - **URL de devolución de llamada:** `https://proyecto-final-atletico-sucre.onrender.com/webhooks/whatsapp`
   - **Token de verificación:** el `WHATSAPP_VERIFY_TOKEN`
   - Pulsa **Verificar y guardar**. La API responde el `hub.challenge` y queda verificado.
3. En **Campos del webhook → Administrar**, suscríbete a **messages**.

### 7. Publicar la app (para el número real)
- Con el número de prueba funciona en modo **Desarrollo**.
- Para el número real, en **Configuración de la app → Básica** escribe la URL de la política de privacidad (la página
  del club: https://proyecto-final-atletico-sucre.vercel.app/registro, que muestra la política de datos) y cambia el
  modo a **Activo** (Publicar).

### 8. Probar
1. En la web: **Ingresar → ¿Olvidaste tu contraseña?** → escribe el celular de una cuenta → **Continuar**.
2. Pulsa **Verificar por WhatsApp**, envía el mensaje **desde ese mismo celular** y vuelve a la página. En unos segundos
   aparece "Crea tu nueva contraseña".
3. En Render → **Logs** verás `Recovery N verified by WhatsApp` (sin celulares ni códigos).

## ¿Qué pasa si Render está dormido?
- **Normalmente no está dormido.** La persona empieza en la web o en la app: `whatsapp-start` despierta a Render (la web
  muestra "Conectando con el servidor…"), y la consulta cada 3 s lo mantiene despierto los 10 minutos del código. Cuando
  llega el mensaje, el servidor está activo.
- **Si el mensaje llega con Render dormido** (por ejemplo, la persona lo envía mucho después): la primera entrega de
  Meta lo despierta pero puede vencerse esperando. Meta **reintenta** las entregas fallidas durante varias horas, con
  intervalos cada vez más largos, y el reintento ya encuentra el servidor despierto. Si para entonces pasaron más de 10
  minutos, el código ya venció y la persona pide uno nuevo.
- Mensajes que no son `RECUPERAR <código>` se ignoran con 200, para que Meta no los reintente.

## Costo
Recibir mensajes y webhooks es gratis. El bot **no responde**, así que no abre conversaciones de pago ni usa plantillas.
