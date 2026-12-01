/** Session data returned by /auth/login, /auth/register and /auth/me. */

export type Role = 'parent' | 'coach';

/** What the panels care about: parents, coaches, and coaches with admin permissions. */
export type PanelRole = 'parent' | 'coach' | 'admin';

export interface SessionUser {
  id: number;
  /** Login identity: WhatsApp number as +57XXXXXXXXXX. */
  phone: string | null;
  role: Role;
  is_admin: boolean;
  is_active: boolean;
  must_change_password: boolean;
  display_name: string;
}

export interface TokenResponse {
  access_token: string;
  token_type: string;
  user: SessionUser;
}

export interface Message {
  detail: string;
}

/** POST /auth/password/whatsapp-start */
export interface RecoveryStart {
  request_id: string;
  code: string;
  /** wa.me/<bot>?text=RECUPERAR <code> */
  whatsapp_url: string;
  expires_in: number;
}

/** POST /auth/password/whatsapp-status: the token comes only once, with status "verified". */
export interface RecoveryStatus {
  status: 'pending' | 'verified' | 'used' | 'expired';
  reset_token: string | null;
}
