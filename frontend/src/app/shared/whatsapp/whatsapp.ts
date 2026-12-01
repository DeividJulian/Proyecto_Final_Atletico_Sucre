import { Observable } from 'rxjs';

/** wa.me without a number: WhatsApp asks which chat or group to send it to (e.g. the category group). */
export function shareLink(text: string): string {
  return `https://wa.me/?text=${encodeURIComponent(text)}`;
}

/**
 * Opens a wa.me link that the API builds. The tab is opened right away, inside the click, so the browser does not
 * block it as a pop-up; the address is set when the answer arrives (or the tab is closed if the call fails).
 */
export function openWhatsApp(link$: Observable<{ whatsapp_url: string }>, onError: (error: unknown) => void): void {
  const tab = typeof window !== 'undefined' ? window.open('about:blank', '_blank') : null;
  link$.subscribe({
    next: ({ whatsapp_url }) => {
      if (tab) tab.location.href = whatsapp_url;
      else window.location.href = whatsapp_url;
    },
    error: (error) => {
      tab?.close();
      onError(error);
    },
  });
}
