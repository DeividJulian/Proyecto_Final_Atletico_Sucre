import { Component, computed, inject } from '@angular/core';
import { toSignal } from '@angular/core/rxjs-interop';
import { NavigationEnd, Router, RouterLink, RouterLinkActive, RouterOutlet } from '@angular/router';
import { filter, map } from 'rxjs';

import { AuthService } from '../../core/auth/auth.service';

@Component({
  selector: 'app-admin-layout',
  imports: [RouterOutlet, RouterLink, RouterLinkActive],
  template: `
    <section class="panel">
      <div class="container">
        <p class="eyebrow">Panel de administración</p>
        <h1 class="panel-title">Hola, {{ name() }}</h1>
        <p class="panel-sub">Gestiona inscripciones, pagos, profesores y la información del club.</p>
        <nav class="tabs" aria-label="Secciones de administración">
          @for (tab of tabs; track tab.path) {
            <a [routerLink]="tab.path" routerLinkActive="active" [routerLinkActiveOptions]="{ exact: tab.path === '/admin' }">{{ tab.label }}</a>
          }
          <a routerLink="/profesor">Asistencia →</a>
        </nav>
        <!-- Keeps the heading order h1 → h2 → h3 for screen readers -->
        <h2 class="visually-hidden">{{ section() }}</h2>
        <router-outlet />
      </div>
    </section>
  `,
})
export class AdminLayout {
  private readonly auth = inject(AuthService);
  private readonly router = inject(Router);
  protected readonly tabs = [
    { path: '/admin', label: 'Resumen' },
    { path: '/admin/inscripciones', label: 'Inscripciones' },
    { path: '/admin/deportistas', label: 'Deportistas' },
    { path: '/admin/pagos', label: 'Pagos' },
    { path: '/admin/recordatorios', label: 'Recordatorios' },
    { path: '/admin/riesgo', label: 'Riesgo de deserción' },
    { path: '/admin/profesores', label: 'Profesores' },
    { path: '/admin/catalogo', label: 'Categorías y horarios' },
    { path: '/admin/contenido', label: 'Noticias y galería' },
    { path: '/admin/avisos', label: 'Avisos' },
    { path: '/admin/ajustes', label: 'Ajustes y app' },
  ];
  private readonly url = toSignal(
    this.router.events.pipe(
      filter((event) => event instanceof NavigationEnd),
      map(() => this.router.url),
    ),
    { initialValue: this.router.url },
  );
  protected readonly section = computed(() => {
    const path = this.url().split(/[?#]/)[0];
    return [...this.tabs].reverse().find((tab) => path.startsWith(tab.path))?.label ?? 'Administración';
  });
  protected readonly name = () => (this.auth.user()?.display_name ?? '').split(' ')[0];
}
