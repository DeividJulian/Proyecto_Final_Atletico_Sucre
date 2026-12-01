import { Component, OnInit, computed, inject, signal } from '@angular/core';
import { RouterLink } from '@angular/router';

import { AdminApiService } from '../../../core/api/admin-api.service';
import { apiErrorMessage } from '../../../core/http/api-error';
import { Reminder, ReminderKind } from '../../../core/models/staff';
import { NotificationService } from '../../../core/services/notification.service';
import { formatCop, formatPhone } from '../../../core/utils/format';

const KIND_TEXT: Record<ReminderKind, string> = {
  overdue: 'Vencida',
  rejected: 'Comprobante rechazado',
  upcoming: 'Por vencer',
};

/**
 * Payment reminders by WhatsApp (wa.me links, no paid API). Each button opens the guardian's chat with a friendly
 * message (from the templates in Ajustes) and marks the reminder as "enviado hoy" so it is not repeated.
 */
@Component({
  selector: 'app-admin-reminders',
  imports: [RouterLink],
  template: `
    <p class="field-hint intro">
      Mensualidades que vencen en los próximos 3 días, vencidas y comprobantes rechazados. El botón abre el chat del acudiente
      con el mensaje escrito: revísalo y pulsa Enviar en WhatsApp. Los textos se editan en
      <a routerLink="/admin/ajustes">Ajustes</a>.
    </p>

    @if (items(); as list) {
      <div class="chips" role="group" aria-label="Filtrar recordatorios">
        <button type="button" class="chip" [attr.aria-pressed]="kind() === null" (click)="kind.set(null)">Todos ({{ list.length }})</button>
        @for (k of kinds; track k) {
          <button type="button" class="chip" [attr.aria-pressed]="kind() === k" (click)="kind.set(k)">{{ kindText[k] }} ({{ count(k) }})</button>
        }
      </div>

      @if (visible().length) {
        <p class="field-hint">{{ pending() }} por enviar hoy.</p>
        <ul class="list" role="list">
          @for (r of visible(); track r.key) {
            <li class="card item" [class.item--sent]="r.sent_today">
              <div class="item__head">
                <div>
                  <h3>{{ r.guardian_name }}</h3>
                  <p class="field-hint">{{ phone(r.guardian_phone) }} · {{ r.player_name }} · {{ r.category_name ?? 'Sin categoría' }}</p>
                </div>
                <span class="pill" [class]="'pill pill--reminder-' + r.kind">{{ kindText[r.kind] }}</span>
              </div>
              <p class="detail"><strong>{{ r.period_label }}</strong> · {{ cop(r.amount) }} · {{ r.detail }}</p>
              <div class="actions">
                <a class="btn" [class.btn--whatsapp]="!r.sent_today" [class.btn--outline]="r.sent_today" [href]="r.whatsapp_url"
                   target="_blank" rel="noopener noreferrer" (click)="markSent(r)">
                  {{ r.sent_today ? 'Enviar otra vez' : 'Enviar por WhatsApp' }}
                </a>
                @if (r.sent_today) {
                  <span class="sent" role="status">✓ Enviado hoy</span>
                }
              </div>
            </li>
          }
        </ul>
      } @else {
        <p class="empty card">{{ list.length ? 'No hay recordatorios de este tipo.' : '¡Todo al día! No hay recordatorios para enviar hoy.' }}</p>
      }
    } @else if (error(); as message) {
      <p class="alert">{{ message }} <button type="button" class="btn btn--outline" (click)="load()">Reintentar</button></p>
    } @else {
      <div class="skeleton"></div>
    }
  `,
  styles: `
    :host { display: grid; gap: 12px; }
    .intro { margin: 0; }
    .list { list-style: none; padding: 0; margin: 0; display: grid; gap: 12px; }
    .item { display: grid; gap: 10px; }
    .item--sent { opacity: 0.75; }
    .item__head { display: flex; justify-content: space-between; gap: 12px; align-items: flex-start; }
    .item__head > div { min-width: 0; }
    .item h3 { font-size: 1.1rem; margin: 0 0 2px; }
    .detail { margin: 0; }
    .actions { display: flex; flex-wrap: wrap; gap: 12px; align-items: center; }
    .sent { color: var(--color-success); font-weight: 700; }
    .pill--reminder-overdue { background: #fde2e2; color: var(--color-danger); }
    .pill--reminder-rejected { background: #fff1d6; color: #8a3d00; }
    .pill--reminder-upcoming { background: var(--color-gray-100); color: var(--color-gray-700); }
    @media (min-width: 1100px) { .list { grid-template-columns: repeat(2, minmax(0, 1fr)); align-items: start; } }
  `,
})
export class AdminReminders implements OnInit {
  private readonly api = inject(AdminApiService);
  private readonly notify = inject(NotificationService);

  protected readonly items = signal<Reminder[] | null>(null);
  protected readonly error = signal<string | null>(null);
  protected readonly kind = signal<ReminderKind | null>(null);
  protected readonly kinds: ReminderKind[] = ['overdue', 'rejected', 'upcoming'];
  protected readonly kindText = KIND_TEXT;
  protected readonly cop = formatCop;
  protected readonly phone = formatPhone;

  protected readonly visible = computed(() => {
    const kind = this.kind();
    return (this.items() ?? []).filter((r) => kind === null || r.kind === kind);
  });
  protected readonly pending = computed(() => this.visible().filter((r) => !r.sent_today).length);

  ngOnInit(): void {
    this.load();
  }

  load(): void {
    this.error.set(null);
    this.items.set(null);
    this.api.reminders().subscribe({
      next: (list) => this.items.set(list),
      error: (err) => this.error.set(apiErrorMessage(err)),
    });
  }

  count(kind: ReminderKind): number {
    return (this.items() ?? []).filter((r) => r.kind === kind).length;
  }

  /** The link opens WhatsApp (default action); meanwhile the reminder is saved as sent today. */
  markSent(reminder: Reminder): void {
    if (reminder.sent_today) return;
    this.items.update((list) => list?.map((r) => (r.key === reminder.key ? { ...r, sent_today: true } : r)) ?? list);
    this.api.markReminderSent(reminder.key).subscribe({
      error: (err) => {
        this.items.update((list) => list?.map((r) => (r.key === reminder.key ? { ...r, sent_today: false } : r)) ?? list);
        this.notify.error(apiErrorMessage(err));
      },
    });
  }
}
