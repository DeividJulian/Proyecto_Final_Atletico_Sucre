import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { Component, signal } from '@angular/core';
import { TestBed } from '@angular/core/testing';

import { API_URL } from '../../core/config/api-url';
import { playerForm } from './family-forms';
import { PlayerFields } from './player-fields';

@Component({
  imports: [PlayerFields],
  template: `<app-player-fields [form]="form" [reserved]="reserved()" [refresh]="refresh()" (categoryChange)="category = $event" />`,
})
class Host {
  form = playerForm();
  reserved = signal<number[]>([]);
  refresh = signal(0);
  category: number | null = null;
}

describe('jersey number selector', () => {
  let http: HttpTestingController;

  beforeEach(() => {
    vi.useFakeTimers();
    TestBed.configureTestingModule({ providers: [provideHttpClient(), provideHttpClientTesting()] });
    http = TestBed.inject(HttpTestingController);
  });

  afterEach(() => {
    vi.useRealTimers();
    http.verify();
  });

  const free = (numbers: number[]) => ({ category_id: 4, category_name: 'Categoría 2014-2015', available: numbers });
  const options = (el: HTMLElement) =>
    Array.from(el.querySelectorAll<HTMLOptionElement>('select[id$="-jersey"] option:not([disabled])')).map((o) => o.textContent?.trim());

  it('asks for birth date and sex first, then lists the free numbers of the estimated category', () => {
    const fixture = TestBed.createComponent(Host);
    fixture.detectChanges();
    expect((fixture.nativeElement as HTMLElement).textContent).toContain('Primero la fecha de nacimiento y el sexo');

    fixture.componentInstance.form.patchValue({ birth_date: '2015-05-10', sex: 'M' });
    fixture.detectChanges();
    vi.advanceTimersByTime(300);
    const request = http.expectOne((r) => r.url === `${API_URL}/public/jersey-numbers`);
    expect(request.request.params.get('birth_date')).toBe('2015-05-10');
    expect(request.request.params.get('sex')).toBe('M');
    request.flush(free([1, 2, 3, 100]));
    fixture.detectChanges();
    expect(options(fixture.nativeElement)).toEqual(['1', '2', '3', '100']);
    expect(fixture.componentInstance.category).toBe(4);
    expect((fixture.nativeElement as HTMLElement).textContent).toContain('4 números libres en Categoría 2014-2015');
  });

  it('hides the numbers a sibling picked and clears a choice that is no longer free', () => {
    const fixture = TestBed.createComponent(Host);
    const host = fixture.componentInstance;
    host.form.patchValue({ birth_date: '2015-05-10', sex: 'M', jersey_number: 2 });
    fixture.detectChanges();
    vi.advanceTimersByTime(300);
    http.expectOne((r) => r.url === `${API_URL}/public/jersey-numbers`).flush(free([1, 2, 3]));
    fixture.detectChanges();
    expect(host.form.controls.jersey_number.value).toBe(2);

    host.reserved.set([2]);
    fixture.detectChanges();
    expect(options(fixture.nativeElement)).toEqual(['1', '3']);
    expect(host.form.controls.jersey_number.value).toBeNull();
  });

  it('reloads the list when asked (after a 409)', () => {
    const fixture = TestBed.createComponent(Host);
    const host = fixture.componentInstance;
    host.form.patchValue({ birth_date: '2015-05-10', sex: 'M' });
    fixture.detectChanges();
    vi.advanceTimersByTime(300);
    http.expectOne((r) => r.url === `${API_URL}/public/jersey-numbers`).flush(free([5, 6]));
    host.refresh.set(1);
    fixture.detectChanges();
    vi.advanceTimersByTime(300);
    http.expectOne((r) => r.url === `${API_URL}/public/jersey-numbers`).flush(free([6]));
    fixture.detectChanges();
    expect(options(fixture.nativeElement)).toEqual(['6']);
  });
});
