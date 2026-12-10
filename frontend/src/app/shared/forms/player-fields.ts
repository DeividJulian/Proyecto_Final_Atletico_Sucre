import { Component, computed, effect, inject, input, output, signal } from '@angular/core';
import { toObservable, toSignal } from '@angular/core/rxjs-interop';
import { ReactiveFormsModule } from '@angular/forms';
import { catchError, combineLatest, debounceTime, distinctUntilChanged, of, startWith, switchMap, tap } from 'rxjs';

import { PublicApiService } from '../../core/api/public-api.service';
import { JerseyNumbers } from '../../core/models/public';

import { BLOOD_TYPES, PLAYER_DOCUMENT_TYPES, SCHOOL_SHIFTS, SEXES } from '../../core/content/labels';
import { PublicContentStore } from '../../core/state/public-content.store';
import { estimateCategory } from '../../core/utils/category';
import { PlayerForm } from './family-forms';
import { FieldError } from './field-error';

/** Fields of one player (deportista). `prefix` keeps the ids unique when there are several children. */
@Component({
  selector: 'app-player-fields',
  imports: [ReactiveFormsModule, FieldError],
  template: `
    <div class="form-grid" [formGroup]="form()">
      <div class="field">
        <label [for]="prefix() + '-first'">Nombres *</label>
        <input [id]="prefix() + '-first'" formControlName="first_names" />
        <app-field-error [control]="form().controls.first_names" />
      </div>
      <div class="field">
        <label [for]="prefix() + '-last'">Apellidos *</label>
        <input [id]="prefix() + '-last'" formControlName="last_names" />
        <app-field-error [control]="form().controls.last_names" />
      </div>
      <div class="field">
        <label [for]="prefix() + '-doctype'">Tipo de documento *</label>
        <select [id]="prefix() + '-doctype'" formControlName="document_type">
          @for (option of documentTypes; track option.value) {
            <option [value]="option.value">{{ option.label }}</option>
          }
        </select>
      </div>
      <div class="field">
        <label [for]="prefix() + '-doc'">Número de documento *</label>
        <input [id]="prefix() + '-doc'" formControlName="document_number" inputmode="numeric" placeholder="Sin puntos" />
        <app-field-error [control]="form().controls.document_number" />
      </div>
      <div class="field">
        <label [for]="prefix() + '-birth'">Fecha de nacimiento *</label>
        <input [id]="prefix() + '-birth'" formControlName="birth_date" type="date" />
        <app-field-error [control]="form().controls.birth_date" />
        @if (category(); as estimate) {
          <p class="field-hint">Categoría estimada: <strong>{{ estimate }}</strong></p>
        }
      </div>
      <fieldset class="field">
        <legend>Sexo *</legend>
        <div class="choice-row">
          @for (option of sexes; track option.value) {
            <label class="choice">
              <input type="radio" formControlName="sex" [value]="option.value" />
              {{ option.label }}
            </label>
          }
        </div>
        <app-field-error [control]="form().controls.sex" />
      </fieldset>
      <div class="field">
        <label [for]="prefix() + '-jersey'">Número de camiseta *</label>
        @if (jerseyError()) {
          <select [id]="prefix() + '-jersey'" disabled>
            <option>{{ jerseyError() }}</option>
          </select>
        } @else if (!jerseys() && !loadingJerseys()) {
          <select [id]="prefix() + '-jersey'" disabled><option>Primero la fecha de nacimiento y el sexo</option></select>
        } @else {
          <select [id]="prefix() + '-jersey'" formControlName="jersey_number" [attr.aria-busy]="loadingJerseys()">
            <option [ngValue]="null" disabled>{{ loadingJerseys() ? 'Buscando números libres…' : 'Elige un número' }}</option>
            @for (n of options(); track n) {
              <option [ngValue]="n">{{ n }}</option>
            }
          </select>
        }
        <app-field-error [control]="form().controls.jersey_number" />
        @if (jerseys(); as j) {
          <p class="field-hint">
            @if (j.category_name) {
              {{ options().length }} números libres en {{ j.category_name }}.
            } @else {
              No hay categoría para esa fecha de nacimiento.
            }
          </p>
        }
      </div>
      <div class="field">
        <label [for]="prefix() + '-school'">Colegio *</label>
        <input [id]="prefix() + '-school'" formControlName="school_name" />
        <app-field-error [control]="form().controls.school_name" />
      </div>
      <div class="field">
        <label [for]="prefix() + '-shift'">Jornada escolar *</label>
        <select [id]="prefix() + '-shift'" formControlName="school_shift">
          <option value="" disabled>Selecciona…</option>
          @for (option of schoolShifts; track option.value) {
            <option [value]="option.value">{{ option.label }}</option>
          }
        </select>
        <app-field-error [control]="form().controls.school_shift" />
        <p class="field-hint">Entrenará en la jornada contraria a la del colegio.</p>
      </div>
      <div class="field">
        <label [for]="prefix() + '-eps'">EPS *</label>
        <input [id]="prefix() + '-eps'" formControlName="eps" placeholder="Ej. Nueva EPS" />
        <app-field-error [control]="form().controls.eps" />
      </div>
      <div class="field">
        <label [for]="prefix() + '-blood'">RH (opcional)</label>
        <select [id]="prefix() + '-blood'" formControlName="blood_type">
          <option value="">No sé / prefiero no decir</option>
          @for (type of bloodTypes; track type) {
            <option [value]="type">{{ type }}</option>
          }
        </select>
      </div>
      <div class="field field--wide">
        <label [for]="prefix() + '-allergies'">Alergias (opcional)</label>
        <textarea [id]="prefix() + '-allergies'" formControlName="allergies" rows="2"></textarea>
      </div>
      <div class="field field--wide">
        <label [for]="prefix() + '-medical'">Condiciones médicas u observaciones (opcional)</label>
        <textarea [id]="prefix() + '-medical'" formControlName="medical_notes" rows="2"></textarea>
      </div>
      <div class="field">
        <label [for]="prefix() + '-ename'">Contacto de emergencia *</label>
        <input [id]="prefix() + '-ename'" formControlName="emergency_contact_name" placeholder="Nombre completo" />
        <app-field-error [control]="form().controls.emergency_contact_name" />
      </div>
      <div class="field">
        <label [for]="prefix() + '-ephone'">Celular de emergencia *</label>
        <input [id]="prefix() + '-ephone'" formControlName="emergency_contact_phone" type="tel" inputmode="tel" />
        <app-field-error [control]="form().controls.emergency_contact_phone" />
      </div>
    </div>
  `,
})
export class PlayerFields {
  readonly form = input.required<PlayerForm>();
  readonly prefix = input('p0');
  /** Numbers already chosen by brothers or sisters of this form that land in the same category. */
  readonly reserved = input<number[]>([]);
  /** Increase it to reload the free numbers (after a 409: another family took one). */
  readonly refresh = input(0);
  /** Category of the free-number list (the parent form uses it to keep siblings from repeating a number). */
  readonly categoryChange = output<number | null>();

  private readonly api = inject(PublicApiService);
  protected readonly jerseys = signal<JerseyNumbers | null>(null);
  protected readonly loadingJerseys = signal(false);
  protected readonly jerseyError = signal<string | null>(null);

  private readonly store = inject(PublicContentStore);
  protected readonly documentTypes = PLAYER_DOCUMENT_TYPES;
  protected readonly sexes = SEXES;
  protected readonly schoolShifts = SCHOOL_SHIFTS;
  protected readonly bloodTypes = BLOOD_TYPES;

  /** Live value of birth date and sex, to preview the category with the club's rule. */
  private readonly values = toSignal(
    toObservable(this.form).pipe(switchMap((form) => form.valueChanges.pipe(startWith(form.getRawValue())))),
    { initialValue: { birth_date: '', sex: '' } as any },
  );

  /** Free numbers minus the ones a sibling of this form already picked in the same category. */
  protected readonly options = computed(() => {
    const reserved = new Set(this.reserved());
    return (this.jerseys()?.available ?? []).filter((n) => !reserved.has(n));
  });

  constructor() {
    const birthAndSex = toObservable(computed(() => {
      const value = this.values();
      const birth = value?.birth_date ?? '';
      const sex = value?.sex ?? '';
      return /^\d{4}-\d{2}-\d{2}$/.test(birth) && (sex === 'M' || sex === 'F') ? `${birth}|${sex}` : '';
    }));
    combineLatest([birthAndSex.pipe(distinctUntilChanged()), toObservable(this.refresh)])
      .pipe(
        debounceTime(300),
        tap(([key]) => {
          this.loadingJerseys.set(!!key);
          if (!key) this.jerseys.set(null);
        }),
        switchMap(([key]) => {
          if (!key) return of(null);
          const [birth_date, sex] = key.split('|');
          return this.api.jerseyNumbers({ birth_date, sex }).pipe(catchError(() => of(null)));
        }),
      )
      .subscribe({
        next: (answer) => {
          this.loadingJerseys.set(false);
          this.jerseyError.set(null);
          if (answer === null && !this.jerseys()) return;
          this.jerseys.set(answer);
          this.categoryChange.emit(answer?.category_id ?? null);
        },
        error: (err) => {
          this.loadingJerseys.set(false);
          console.error('Error loading jersey numbers:', err);
          this.jerseyError.set('No se pudieron cargar los números. Verifica tu conexión.');
          this.jerseys.set(null);
        },
      });

    // A number that is no longer offered (taken, reserved by a sibling, or another category) is cleared
    effect(() => {
      const control = this.form().controls.jersey_number;
      const current = control.value;
      if (current !== null && this.jerseys() && !this.options().includes(Number(current))) control.setValue(null);
    });
  }

  protected readonly category = computed(() => {
    const value = this.values();
    if (!value?.birth_date) return null;
    return estimateCategory(value.birth_date, value.sex ?? '', this.store.categories());
  });
}
