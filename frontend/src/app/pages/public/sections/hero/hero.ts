import { Component, computed, inject } from '@angular/core';
import { RouterLink } from '@angular/router';

import { DEFAULT_WHATSAPP } from '../../../../core/config/api-url';
import { CLUB } from '../../../../core/content/club-content';
import { PublicContentStore } from '../../../../core/state/public-content.store';
import { whatsappLink } from '../../../../core/utils/format';

@Component({
  selector: 'app-hero',
  imports: [RouterLink],
  templateUrl: './hero.html',
  styleUrl: './hero.css',
})
export class Hero {
  private readonly store = inject(PublicContentStore);
  protected readonly club = CLUB;
  protected readonly whatsappUrl = computed(() => whatsappLink(this.store.club()?.whatsapp ?? DEFAULT_WHATSAPP));
  /**
   * The video (4.8 MB) only plays by itself on wide screens. On phones it waits for the play button, so parents on
   * mobile data do not spend it and the page loads faster. Users who prefer less motion or save data never get autoplay.
   */
  protected readonly autoplay = shouldAutoplay();
}

function shouldAutoplay(): boolean {
  if (typeof window === 'undefined' || !window.matchMedia) return false;
  const saveData = (navigator as Navigator & { connection?: { saveData?: boolean } }).connection?.saveData === true;
  return (
    !saveData &&
    window.matchMedia('(min-width: 900px)').matches &&
    !window.matchMedia('(prefers-reduced-motion: reduce)').matches
  );
}
