import { environment } from '../../../environments/environment';

/** Base URL of the FastAPI backend (Render in production, uvicorn locally). */
export const API_URL = environment.apiUrl.replace(/\/$/, '');

/** Club WhatsApp used while /public/club has not answered yet (Render may be waking up). */
export const DEFAULT_WHATSAPP = '573218543957';

/**
 * Image path of a gallery item: photos uploaded from the app are served by the API (/public/gallery/{id}/image);
 * the rest are files of the website (/img/...) or full URLs.
 */
export function mediaUrl(path: string): string {
  return path.startsWith('/public/') ? `${API_URL}${path}` : path;
}
