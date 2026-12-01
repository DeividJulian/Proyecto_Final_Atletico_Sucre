import { Component, computed, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { RouterLink } from '@angular/router';

import { DEFAULT_WHATSAPP } from '../../../core/config/api-url';
import { PublicContentStore } from '../../../core/state/public-content.store';
import { whatsappLink } from '../../../core/utils/format';

/**
 * Without email, the parent writes to the club by WhatsApp. An admin generates a temporary password from the panel
 * and sends it back by WhatsApp; on the next login the platform asks for a new one.
 */
@Component({
  selector: 'app-forgot-password',
  imports: [FormsModule, RouterLink],
  template: `
    <section class="auth-page">
      <div class="container">
        <div class="auth-card">
          <p class="eyebrow">Recuperar acceso</p>
          <h1>¿Olvidaste tu contraseña?</h1>
          <p class="lead">Escríbenos por WhatsApp y te enviamos una <strong>clave temporal</strong>. Al entrar con ella, la plataforma te pedirá crear una nueva.</p>

          <ol class="steps">
            <li>Escribe tu nombre (opcional) y pulsa <strong>Escríbenos por WhatsApp</strong>.</li>
            <li>Envía el mensaje desde el mismo celular con el que te registraste.</li>
            <li>Te respondemos con la clave temporal. Entra con tu celular y esa clave.</li>
          </ol>

          <div class="field">
            <label for="fp-name">Tu nombre (para que te encontremos más rápido)</label>
            <input id="fp-name" type="text" autocomplete="name" [(ngModel)]="name" maxlength="80" />
          </div>

          <div class="form-actions">
            <a class="btn btn--whatsapp btn--block" [href]="link()" target="_blank" rel="noopener noreferrer">Escríbenos por WhatsApp</a>
          </div>

          <div class="auth-links">
            <a routerLink="/ingresar">Volver a ingresar</a>
          </div>
        </div>
      </div>
    </section>
  `,
  styles: `
    .steps { margin: 0 0 16px; padding-left: 20px; display: grid; gap: 6px; }
  `,
})
export class ForgotPassword {
  private readonly store = inject(PublicContentStore);

  constructor() {
    void this.store.load(); // the club's WhatsApp number (falls back to the default one)
  }
  protected readonly name = signal('');
  protected readonly link = computed(() => {
    const who = this.name().trim();
    const text =
      'Hola, olvidé mi contraseña de la plataforma del Club Atlético Sucre. ' +
      (who ? `Mi nombre es ${who}. ` : '') +
      '¿Me pueden enviar una clave temporal? Gracias.';
    return whatsappLink(this.store.club()?.whatsapp ?? DEFAULT_WHATSAPP, text);
  });
}
