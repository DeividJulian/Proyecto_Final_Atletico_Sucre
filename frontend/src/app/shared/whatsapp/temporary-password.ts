import { Component, inject, input, signal } from '@angular/core';

import { AdminApiService } from '../../core/api/admin-api.service';
import { apiErrorMessage } from '../../core/http/api-error';
import { TemporaryPassword } from '../../core/models/staff';
import { NotificationService } from '../../core/services/notification.service';
import { formatPhone } from '../../core/utils/format';
import { ConfirmService } from '../confirm/confirm.service';

/**
 * "Generar clave temporal": replaces the password of a parent or coach account with a random one and shows the
 * WhatsApp link with the message ready. The person must create a new password on the next login.
 */
@Component({
  selector: 'app-temporary-password',
  template: `
    @if (result(); as r) {
      <div class="temp" role="status">
        <p>
          Clave temporal de <strong>{{ name() }}</strong>: <code class="temp__code">{{ r.password }}</code>
          <br /><span class="field-hint">Celular {{ phone(r.phone) }}. Al entrar, deberá crear una nueva.</span>
        </p>
        <div class="temp__actions">
          <a class="btn btn--whatsapp" [href]="r.whatsapp_url" target="_blank" rel="noopener noreferrer">Enviar por WhatsApp</a>
          <button type="button" class="link-btn" (click)="result.set(null)">Listo</button>
        </div>
      </div>
    } @else {
      <button type="button" class="btn btn--outline" (click)="generate()" [disabled]="busy()">
        {{ busy() ? 'Generando…' : 'Generar clave temporal' }}
      </button>
    }
  `,
  styles: `
    .temp {
      background: var(--color-gray-50);
      border: 1px solid var(--color-gray-200);
      border-left: 4px solid var(--color-whatsapp);
      border-radius: var(--radius-sm);
      padding: 12px;
      display: grid;
      gap: 10px;
    }
    .temp p { margin: 0; }
    .temp__code { font-size: 1.1rem; font-weight: 700; letter-spacing: 1px; background: var(--color-white); padding: 2px 8px; border-radius: 6px; }
    .temp__actions { display: flex; flex-wrap: wrap; gap: 10px; align-items: center; }
  `,
})
export class TemporaryPasswordButton {
  private readonly api = inject(AdminApiService);
  private readonly notify = inject(NotificationService);
  private readonly confirm = inject(ConfirmService);

  readonly userId = input.required<number>();
  readonly name = input.required<string>();

  protected readonly result = signal<TemporaryPassword | null>(null);
  protected readonly busy = signal(false);
  protected readonly phone = formatPhone;

  async generate(): Promise<void> {
    const ok = await this.confirm.ask({
      title: 'Generar clave temporal',
      message: `La contraseña actual de ${this.name()} dejará de funcionar. Le enviarás la nueva por WhatsApp.`,
      confirmText: 'Generar',
    });
    if (!ok) return;
    this.busy.set(true);
    this.api.temporaryPassword(this.userId()).subscribe({
      next: (answer) => {
        this.busy.set(false);
        this.result.set(answer);
      },
      error: (err) => {
        this.busy.set(false);
        this.notify.error(apiErrorMessage(err));
      },
    });
  }
}
