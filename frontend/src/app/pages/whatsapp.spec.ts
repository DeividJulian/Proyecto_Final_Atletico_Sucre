import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { Router, provideRouter } from '@angular/router';

import { API_URL } from '../core/config/api-url';
import { PublicClub } from '../core/models/public';
import { PublicContentStore } from '../core/state/public-content.store';
import { shareLink } from '../shared/whatsapp/whatsapp';
import { AdminReminders } from './admin/reminders/admin-reminders';
import { ForgotPassword } from './auth/forgot-password/forgot-password';
import { ChildPayments } from './padre/child-payments/child-payments';

const CLUB = { whatsapp: '573218543957', enrollment_fee: 20000, monthly_fee: 65000, due_day: 5 } as PublicClub;

const REMINDER = {
  key: 'overdue:1:2026-12', kind: 'overdue', player_id: 1, player_name: 'Mateo Castro', category_name: 'Categoría 2014-2015',
  guardian_name: 'Andrés Castro', guardian_phone: '3101000001', period_label: 'noviembre de 2026', amount: 65000,
  detail: '1 mes(es) vencido(s)', sent_today: false, whatsapp_url: 'https://wa.me/573101000001?text=Hola',
};

describe('WhatsApp instead of email', () => {
  let http: HttpTestingController;
  let store: PublicContentStore;

  beforeEach(() => {
    TestBed.configureTestingModule({ providers: [provideRouter([]), provideHttpClient(), provideHttpClientTesting()] });
    http = TestBed.inject(HttpTestingController);
    store = TestBed.inject(PublicContentStore);
    vi.spyOn(store, 'load').mockResolvedValue();
    store.club.set(CLUB);
  });

  afterEach(() => http.verify());

  it('forgot password without the bot: opens the club chat asking for a temporary password', () => {
    const fixture = TestBed.createComponent(ForgotPassword);
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    const page = fixture.componentInstance as any;
    page.name.set('Laura Gómez');
    fixture.detectChanges();
    http.expectOne(`${API_URL}/auth/password/methods`).flush({ whatsapp_bot: false });
    fixture.detectChanges();
    const link = (fixture.nativeElement as HTMLElement).querySelector('a.btn--whatsapp') as HTMLAnchorElement;
    expect(link.href.startsWith('https://wa.me/573218543957?text=')).toBe(true);
    const text = decodeURIComponent(link.href.split('text=')[1]);
    expect(text).toContain('Laura Gómez');
    expect(text).toContain('clave temporal');
  });

  it('forgot password with the bot: code, WhatsApp link, polling every 3 s and new password', () => {
    vi.useFakeTimers();
    try {
      const fixture = TestBed.createComponent(ForgotPassword);
      // eslint-disable-next-line @typescript-eslint/no-explicit-any
      const page = fixture.componentInstance as any;
      fixture.detectChanges();
      http.expectOne(`${API_URL}/auth/password/methods`).flush({ whatsapp_bot: true });
      expect(page.step()).toBe('phone');

      page.phoneForm.setValue({ phone: '310 100 0001' });
      page.start();
      http.expectOne(`${API_URL}/auth/password/whatsapp-start`).flush({
        request_id: 'req-123456789', code: '482913', expires_in: 600,
        whatsapp_url: 'https://wa.me/573001112233?text=RECUPERAR%20482913',
      });
      fixture.detectChanges();
      const link = (fixture.nativeElement as HTMLElement).querySelector('a.btn--whatsapp') as HTMLAnchorElement;
      expect(link.textContent).toContain('Verificar por WhatsApp');
      expect(link.href).toBe('https://wa.me/573001112233?text=RECUPERAR%20482913');

      // First check right away, then every 3 s
      const first = http.expectOne(`${API_URL}/auth/password/whatsapp-status`);
      expect(first.request.body).toEqual({ request_id: 'req-123456789' });
      first.flush({ status: 'pending', reset_token: null });
      vi.advanceTimersByTime(3000);
      http.expectOne(`${API_URL}/auth/password/whatsapp-status`).flush({ status: 'verified', reset_token: 'token-unico-0123456789' });
      expect(page.step()).toBe('password');
      vi.advanceTimersByTime(9000);
      http.expectNone(`${API_URL}/auth/password/whatsapp-status`); // polling stopped

      const navigate = vi.spyOn(TestBed.inject(Router), 'navigateByUrl').mockResolvedValue(true);
      page.passwordForm.setValue({ password: 'NuevaClave2027', confirm: 'NuevaClave2027' });
      page.save();
      const reset = http.expectOne(`${API_URL}/auth/password/whatsapp-reset`);
      expect(reset.request.body).toEqual({ reset_token: 'token-unico-0123456789', new_password: 'NuevaClave2027' });
      reset.flush({ detail: 'Contraseña actualizada.' });
      expect(navigate).toHaveBeenCalledWith('/ingresar');
    } finally {
      vi.useRealTimers();
    }
  });

  it('reminders: the button marks the reminder as sent today', () => {
    const fixture = TestBed.createComponent(AdminReminders);
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    const page = fixture.componentInstance as any;
    fixture.detectChanges();
    http.expectOne(`${API_URL}/admin/reminders`).flush([REMINDER, { ...REMINDER, key: 'upcoming:2:2026-12', kind: 'upcoming' }]);
    fixture.detectChanges();
    expect(page.count('overdue')).toBe(1);
    expect(page.pending()).toBe(2);

    page.markSent(page.items()[0]);
    const sent = http.expectOne(`${API_URL}/admin/reminders/sent`);
    expect(sent.request.body).toEqual({ key: 'overdue:1:2026-12' });
    sent.flush(null);
    fixture.detectChanges();
    expect(page.pending()).toBe(1);
    expect((fixture.nativeElement as HTMLElement).textContent).toContain('Enviado hoy');

    page.kind.set('upcoming');
    expect(page.visible().map((r: { key: string }) => r.key)).toEqual(['upcoming:2:2026-12']);
  });

  it('parent payments: "Enviar comprobante por WhatsApp" names the child, the month and the value', () => {
    const fixture = TestBed.createComponent(ChildPayments);
    fixture.componentRef.setInput('player', { id: 1, full_name: 'Mateo Castro', monthly_fee: 65000, enrollment_status: 'approved' });
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    const page = fixture.componentInstance as any;
    fixture.detectChanges();
    http.expectOne((r) => r.url.startsWith(`${API_URL}/me/players/1/payments`)).flush({
      player_id: 1, is_up_to_date: false, enrollment_paid: true, overdue_months: 1, amount_due: 65000, payments: [],
      months: [
        { year: 2026, month: 10, month_name: 'Octubre', status: 'paid', payment_id: 3 },
        { year: 2026, month: 11, month_name: 'Noviembre', status: 'overdue', payment_id: null },
        { year: 2026, month: 12, month_name: 'Diciembre', status: 'due', payment_id: null },
      ],
    });
    fixture.detectChanges();
    expect(page.proofOptions().map((o: { label: string }) => o.label)).toEqual(['Noviembre 2026', 'Diciembre 2026']);
    const text = () => decodeURIComponent(page.proofUrl().split('text=')[1]);
    expect(page.proofUrl().startsWith('https://wa.me/573218543957?text=')).toBe(true);
    expect(text()).toMatch(/^Comprobante de Mateo Castro – Noviembre 2026 – \$\s?65\.000$/);
    page.proofKey.set('2026-12');
    expect(text()).toContain('Diciembre 2026');
  });

  it('announcements: share link without a number (WhatsApp asks for the group)', () => {
    const link = shareLink('📣 *Partido*\nSábado 8 a. m.');
    expect(link.startsWith('https://wa.me/?text=')).toBe(true);
    expect(decodeURIComponent(link.split('text=')[1])).toBe('📣 *Partido*\nSábado 8 a. m.');
  });
});
