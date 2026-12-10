import { HttpClient, HttpParams } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { Observable } from 'rxjs';

import { API_URL } from '../config/api-url';
import { Player, PlayerDetail } from '../models/family';
import {
  AppReleaseFull,
  ClubSettings,
  CoachProfile,
  Overdue,
  PaginatedResponse,
  PaymentAdmin,
  PaymentAdminInput,
  PlayerAdminUpdate,
  Reminder,
  RiskReport,
  Stats,
  TemporaryPassword,
  WhatsAppMessage,
} from '../models/staff';

function params(values: Record<string, string | number | null | undefined>): HttpParams {
  let result = new HttpParams();
  for (const [key, value] of Object.entries(values)) {
    if (value !== null && value !== undefined && value !== '') result = result.set(key, String(value));
  }
  return result;
}

/** Admin panel calls (/admin/*). Simple catalogs (venues, categories, sessions, gallery, news) use CrudApi. */
@Injectable({ providedIn: 'root' })
export class AdminApiService {
  private readonly http = inject(HttpClient);
  private readonly base = `${API_URL}/admin`;

  stats(): Observable<Stats> {
    return this.http.get<Stats>(`${this.base}/stats`);
  }

  risk(categoryId: number | null = null): Observable<RiskReport> {
    return this.http.get<RiskReport>(`${this.base}/risk`, { params: params({ category_id: categoryId }) });
  }

  // ---------- enrollments and players

  enrollments(status = 'pending', page = 1, size = 20): Observable<PaginatedResponse<Player>> {
    return this.http.get<PaginatedResponse<Player>>(`${this.base}/enrollments`, { params: { status, page, size } });
  }

  approve(playerId: number, data: { category_id?: number | null; monthly_fee?: number | null }): Observable<Player> {
    return this.http.post<Player>(`${this.base}/enrollments/${playerId}/approve`, data);
  }

  reject(playerId: number, reason: string): Observable<Player> {
    return this.http.post<Player>(`${this.base}/enrollments/${playerId}/reject`, { reason });
  }

  /** Message for the family after approving or rejecting. */
  enrollmentWhatsApp(playerId: number): Observable<WhatsAppMessage> {
    return this.http.get<WhatsAppMessage>(`${this.base}/enrollments/${playerId}/whatsapp`);
  }

  players(filters: { q?: string; category_id?: number | null; status?: string | null; page?: number; size?: number }): Observable<PaginatedResponse<Player>> {
    return this.http.get<PaginatedResponse<Player>>(`${this.base}/players`, { params: params(filters) });
  }

  player(id: number): Observable<PlayerDetail> {
    return this.http.get<PlayerDetail>(`${this.base}/players/${id}`);
  }

  updatePlayer(id: number, data: PlayerAdminUpdate): Observable<PlayerDetail> {
    return this.http.put<PlayerDetail>(`${this.base}/players/${id}`, data);
  }

  // ---------- payments

  payments(filters: { status?: string | null; player_id?: number | null; year?: number | null; month?: number | null; page?: number; size?: number }): Observable<PaginatedResponse<PaymentAdmin>> {
    return this.http.get<PaginatedResponse<PaymentAdmin>>(`${this.base}/payments`, { params: params(filters) });
  }

  registerPayment(data: PaymentAdminInput): Observable<PaymentAdmin> {
    return this.http.post<PaymentAdmin>(`${this.base}/payments`, data);
  }

  verifyPayment(id: number): Observable<PaymentAdmin> {
    return this.http.post<PaymentAdmin>(`${this.base}/payments/${id}/verify`, {});
  }

  rejectPayment(id: number, reason: string): Observable<PaymentAdmin> {
    return this.http.post<PaymentAdmin>(`${this.base}/payments/${id}/reject`, { reason });
  }

  receipt(id: number): Observable<Blob> {
    return this.http.get(`${this.base}/payments/${id}/receipt`, { responseType: 'blob' });
  }

  overdue(): Observable<Overdue[]> {
    return this.http.get<Overdue[]>(`${this.base}/payments/overdue`);
  }

  reminders(): Observable<Reminder[]> {
    return this.http.get<Reminder[]>(`${this.base}/reminders`);
  }

  markReminderSent(key: string): Observable<void> {
    return this.http.post<void>(`${this.base}/reminders/sent`, { key });
  }

  exportPayments(): Observable<Blob> {
    return this.http.get(`${this.base}/payments/export.csv`, { responseType: 'blob' });
  }

  // ---------- coaches

  coaches(): Observable<CoachProfile[]> {
    return this.http.get<CoachProfile[]>(`${this.base}/coaches`);
  }

  saveCoach(id: number | null, data: Omit<CoachProfile, 'id' | 'has_account' | 'user_id' | 'phone' | 'account_active'>): Observable<CoachProfile> {
    return id === null
      ? this.http.post<CoachProfile>(`${this.base}/coaches`, data)
      : this.http.put<CoachProfile>(`${this.base}/coaches/${id}`, data);
  }

  createCoachAccount(id: number, phone: string, password: string): Observable<CoachProfile> {
    return this.http.post<CoachProfile>(`${this.base}/coaches/${id}/account`, { phone, password });
  }

  setCoachPhone(id: number, phone: string): Observable<CoachProfile> {
    return this.http.put<CoachProfile>(`${this.base}/coaches/${id}/account/phone`, { phone });
  }

  /** New random password for a parent or coach account (must change it on the next login). */
  temporaryPassword(userId: number): Observable<TemporaryPassword> {
    return this.http.post<TemporaryPassword>(`${this.base}/users/${userId}/temporary-password`, {});
  }

  setCoachActive(id: number, active: boolean): Observable<CoachProfile> {
    return this.http.post<CoachProfile>(`${this.base}/coaches/${id}/account/active`, {}, { params: { active } });
  }

  // ---------- settings and app releases

  settings(): Observable<ClubSettings> {
    return this.http.get<ClubSettings>(`${this.base}/settings`);
  }

  saveSettings(data: ClubSettings): Observable<ClubSettings> {
    return this.http.put<ClubSettings>(`${this.base}/settings`, data);
  }

  releases(): Observable<AppReleaseFull[]> {
    return this.http.get<AppReleaseFull[]>(`${this.base}/app-releases`);
  }

  publishRelease(data: Omit<AppReleaseFull, 'id' | 'released_at'>): Observable<AppReleaseFull> {
    return this.http.post<AppReleaseFull>(`${this.base}/app-releases`, data);
  }

  makeCurrent(id: number): Observable<AppReleaseFull> {
    return this.http.post<AppReleaseFull>(`${this.base}/app-releases/${id}/current`, {});
  }
}

/** Generic list/create/update/delete for the admin catalogs that share the same REST shape. */
@Injectable({ providedIn: 'root' })
export class CrudApi {
  private readonly http = inject(HttpClient);

  list<T>(path: string): Observable<T[]> {
    return this.http.get<T[]>(`${API_URL}${path}`);
  }

  save<T>(path: string, id: number | null, data: unknown): Observable<T> {
    return id === null ? this.http.post<T>(`${API_URL}${path}`, data) : this.http.put<T>(`${API_URL}${path}/${id}`, data);
  }

  remove(path: string, id: number): Observable<void> {
    return this.http.delete<void>(`${API_URL}${path}/${id}`);
  }
}
