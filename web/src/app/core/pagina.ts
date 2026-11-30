import { Directive, inject, signal } from '@angular/core';
import { SupabaseService } from './supabase.service';

/** Base de cada pantalla: acceso a la BD y mensajes de éxito/error. */
@Directive()
export abstract class Pagina {
  protected sb = inject(SupabaseService);
  protected db = this.sb.db;
  error = signal('');
  exito = signal('');

  /** Ejecuta una acción mostrando el error de Postgres tal cual (UNIQUE, trigger, RLS). */
  protected async run(fn: () => Promise<unknown>, mensajeOk = '') {
    this.error.set(''); this.exito.set('');
    try { await fn(); if (mensajeOk) this.exito.set(mensajeOk); }
    catch (e: any) { this.error.set(e.message ?? String(e)); }
  }
}

export const MENSAJES = `
  @if (error()) { <p class="error">⚠ {{ error() }}</p> }
  @if (exito()) { <p class="exito">✔ {{ exito() }}</p> }
`;

/** Fecha/hora local (input datetime-local) → ISO con zona. */
export const aISO = (local: string) => new Date(local).toISOString();
