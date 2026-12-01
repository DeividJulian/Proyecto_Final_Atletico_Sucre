import { Component, DestroyRef, OnInit, computed, inject, signal } from '@angular/core';
import { FormControl, FormGroup, FormsModule, ReactiveFormsModule, Validators } from '@angular/forms';
import { Router, RouterLink } from '@angular/router';
import { Subscription, interval, startWith, switchMap } from 'rxjs';

import { AuthService } from '../../../core/auth/auth.service';
import { DEFAULT_WHATSAPP } from '../../../core/config/api-url';
import { apiErrorMessage } from '../../../core/http/api-error';
import { RecoveryStart } from '../../../core/models/auth';
import { NotificationService } from '../../../core/services/notification.service';
import { PublicContentStore } from '../../../core/state/public-content.store';
import { whatsappLink } from '../../../core/utils/format';
import { FieldError } from '../../../shared/forms/field-error';
import { colombianPhone, matchFields, strongPassword } from '../../../shared/forms/validators';

type Step = 'loading' | 'club' | 'phone' | 'waiting' | 'password' | 'expired';

/** Polling interval while waiting for the WhatsApp message. */
export const POLL_MS = 3000;

/**
 * Password recovery without email.
 * - With the club's WhatsApp bot configured: the user types the phone, sends "RECUPERAR <code>" to the bot from that
 *   same WhatsApp, the page notices it (polling every 3 s) and asks for the new password.
 * - Without it: the user writes to the club and an admin sends a temporary password.
 */
@Component({
  selector: 'app-forgot-password',
  imports: [FormsModule, ReactiveFormsModule, RouterLink, FieldError],
  template: `
    <section class="auth-page">
      <div class="container">
        <div class="auth-card">
          <p class="eyebrow">Recuperar acceso</p>
          <h1>¿Olvidaste tu contraseña?</h1>

          @if (error(); as message) {
            <p class="alert" role="alert">{{ message }}</p>
          }

          @switch (step()) {
            @case ('loading') {
              <div class="skeleton" aria-busy="true"></div>
            }

            @case ('phone') {
              <p class="lead">Escribe tu celular. Te daremos un código para enviarlo desde tu WhatsApp y así confirmar que eres tú.</p>
              <form [formGroup]="phoneForm" (ngSubmit)="start()" novalidate>
                <div class="field">
                  <label for="fp-phone">Celular (WhatsApp)</label>
                  <input id="fp-phone" type="tel" inputmode="tel" autocomplete="tel-national" formControlName="phone" placeholder="321 854 3957" />
                  <app-field-error [control]="phoneForm.controls.phone" />
                </div>
                <div class="form-actions">
                  <button class="btn btn--primary btn--block" type="submit" [disabled]="busy()">{{ busy() ? 'Generando código…' : 'Continuar' }}</button>
                </div>
              </form>
            }

            @case ('waiting') {
              @if (started(); as s) {
                <ol class="steps">
                  <li>Pulsa <strong>Verificar por WhatsApp</strong>. Se abre el chat del club con el mensaje <code>RECUPERAR {{ s.code }}</code>.</li>
                  <li>Envíalo <strong>desde el celular con el que te registraste</strong> y vuelve a esta página.</li>
                </ol>
                <a class="btn btn--whatsapp btn--block" [href]="s.whatsapp_url" target="_blank" rel="noopener noreferrer">Verificar por WhatsApp</a>
                <p class="waiting" role="status" aria-live="polite">
                  <span class="spinner" aria-hidden="true"></span> Esperando tu mensaje… El código vence en 10 minutos.
                </p>
                <button type="button" class="link-btn" (click)="restart()">Usar otro celular</button>
              }
            }

            @case ('password') {
              <p class="lead">¡Listo, confirmamos que eres tú! Crea tu nueva contraseña.</p>
              <form [formGroup]="passwordForm" (ngSubmit)="save()" novalidate>
                <div class="field">
                  <label for="fp-new">Nueva contraseña</label>
                  <input id="fp-new" type="password" autocomplete="new-password" formControlName="password" />
                  <app-field-error [control]="passwordForm.controls.password" />
                  <p class="field-hint">Mínimo 8 caracteres, con letras y números.</p>
                </div>
                <div class="field">
                  <label for="fp-confirm">Repite la contraseña</label>
                  <input id="fp-confirm" type="password" autocomplete="new-password" formControlName="confirm" />
                  @if (passwordForm.hasError('mismatch') && passwordForm.controls.confirm.touched) {
                    <p class="field-error">Las contraseñas no coinciden.</p>
                  }
                </div>
                <div class="form-actions">
                  <button class="btn btn--primary btn--block" type="submit" [disabled]="busy()">{{ busy() ? 'Guardando…' : 'Guardar contraseña' }}</button>
                </div>
              </form>
            }

            @case ('expired') {
              <p class="lead">El código venció o ya se usó. Pide uno nuevo.</p>
              <button type="button" class="btn btn--primary btn--block" (click)="restart()">Pedir otro código</button>
            }

            @case ('club') {
              <p class="lead">Escríbenos por WhatsApp y te enviamos una <strong>clave temporal</strong>. Al entrar con ella, la plataforma te pedirá crear una nueva.</p>
            }
          }

          @if (step() === 'club' || step() === 'phone' || step() === 'expired') {
            <div class="club" [class.club--main]="step() === 'club'">
              @if (step() !== 'club') {
                <p class="field-hint">¿No tienes acceso a ese WhatsApp? Pide ayuda al club:</p>
              }
              <div class="field">
                <label for="fp-name">Tu nombre (para que te encontremos más rápido)</label>
                <input id="fp-name" type="text" autocomplete="name" [(ngModel)]="name" maxlength="80" />
              </div>
              <a class="btn btn--block" [class.btn--whatsapp]="step() === 'club'" [class.btn--outline]="step() !== 'club'"
                 [href]="clubLink()" target="_blank" rel="noopener noreferrer">Escríbenos por WhatsApp</a>
            </div>
          }

          <div class="auth-links">
            <a routerLink="/ingresar">Volver a ingresar</a>
          </div>
        </div>
      </div>
    </section>
  `,
  styles: `
    .steps { margin: 0 0 16px; padding-left: 20px; display: grid; gap: 6px; }
    .waiting { display: flex; gap: 10px; align-items: center; margin: 14px 0 6px; color: var(--color-gray-700); }
    .spinner {
      width: 16px; height: 16px; border-radius: 50%; flex: none;
      border: 3px solid var(--color-gray-200); border-top-color: var(--color-whatsapp);
      animation: spin 0.9s linear infinite;
    }
    @keyframes spin { to { transform: rotate(360deg); } }
    @media (prefers-reduced-motion: reduce) { .spinner { animation: none; } }
    .club { margin-top: 18px; padding-top: 14px; border-top: 1px solid var(--color-gray-200); display: grid; gap: 8px; }
    .club--main { margin-top: 0; padding-top: 0; border-top: 0; }
    .club p { margin: 0; }
  `,
})
export class ForgotPassword implements OnInit {
  private readonly auth = inject(AuthService);
  private readonly store = inject(PublicContentStore);
  private readonly router = inject(Router);
  private readonly notify = inject(NotificationService);
  private readonly destroyRef = inject(DestroyRef);

  protected readonly step = signal<Step>('loading');
  protected readonly started = signal<RecoveryStart | null>(null);
  protected readonly busy = signal(false);
  protected readonly error = signal<string | null>(null);
  protected readonly name = signal('');
  private polling: Subscription | null = null;
  private resetToken: string | null = null;

  protected readonly phoneForm = new FormGroup({
    phone: new FormControl('', { nonNullable: true, validators: [Validators.required, colombianPhone] }),
  });
  protected readonly passwordForm = new FormGroup(
    {
      password: new FormControl('', { nonNullable: true, validators: [Validators.required, strongPassword] }),
      confirm: new FormControl('', { nonNullable: true, validators: [Validators.required] }),
    },
    { validators: matchFields('password', 'confirm') },
  );

  protected readonly clubLink = computed(() => {
    const who = this.name().trim();
    const text =
      'Hola, olvidé mi contraseña de la plataforma del Club Atlético Sucre. ' +
      (who ? `Mi nombre es ${who}. ` : '') +
      '¿Me pueden enviar una clave temporal? Gracias.';
    return whatsappLink(this.store.club()?.whatsapp ?? DEFAULT_WHATSAPP, text);
  });

  constructor() {
    this.destroyRef.onDestroy(() => this.stopPolling());
  }

  ngOnInit(): void {
    void this.store.load(); // the club's WhatsApp number for the fallback
    this.auth.recoveryMethods().subscribe({
      next: ({ whatsapp_bot }) => this.step.set(whatsapp_bot ? 'phone' : 'club'),
      error: () => this.step.set('club'),
    });
  }

  start(): void {
    this.phoneForm.markAllAsTouched();
    if (this.phoneForm.invalid || this.busy()) return;
    this.busy.set(true);
    this.error.set(null);
    this.auth.recoveryStart(this.phoneForm.getRawValue().phone).subscribe({
      next: (answer) => {
        this.busy.set(false);
        this.started.set(answer);
        this.step.set('waiting');
        this.startPolling(answer.request_id);
      },
      error: (err) => {
        this.busy.set(false);
        this.error.set(apiErrorMessage(err));
      },
    });
  }

  private startPolling(requestId: string): void {
    this.stopPolling();
    this.polling = interval(POLL_MS)
      .pipe(
        startWith(0),
        switchMap(() => this.auth.recoveryStatus(requestId)),
      )
      .subscribe({
        next: (status) => {
          if (status.status === 'verified' && status.reset_token) {
            this.resetToken = status.reset_token;
            this.stopPolling();
            this.step.set('password');
          } else if (status.status === 'expired' || status.status === 'used') {
            this.stopPolling();
            this.step.set('expired');
          }
        },
        error: (err) => {
          this.stopPolling();
          this.error.set(apiErrorMessage(err));
          this.step.set('expired');
        },
      });
  }

  private stopPolling(): void {
    this.polling?.unsubscribe();
    this.polling = null;
  }

  restart(): void {
    this.stopPolling();
    this.started.set(null);
    this.resetToken = null;
    this.error.set(null);
    this.step.set('phone');
  }

  save(): void {
    this.passwordForm.markAllAsTouched();
    if (this.passwordForm.invalid || !this.resetToken || this.busy()) return;
    this.busy.set(true);
    this.auth.recoveryReset(this.resetToken, this.passwordForm.getRawValue().password).subscribe({
      next: (answer) => {
        this.busy.set(false);
        this.notify.success(answer.detail);
        void this.router.navigateByUrl('/ingresar');
      },
      error: (err) => {
        this.busy.set(false);
        this.error.set(apiErrorMessage(err));
      },
    });
  }
}
