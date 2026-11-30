import { Injectable, signal } from '@angular/core';
import { createClient } from '@supabase/supabase-js';
import { environment } from '../../environments/environment';

export type Rol = 'ADMINISTRADOR' | 'MEDICO' | 'RECEPCIONISTA' | 'FACTURADOR' | 'PACIENTE' | 'ENFERMERO';
export interface Perfil { id_usuario: number; username: string; rol: Rol; id_profesional: number | null; id_paciente: number | null; }

@Injectable({ providedIn: 'root' })
export class SupabaseService {
  readonly db = createClient(environment.supabaseUrl, environment.supabaseKey);
  readonly perfil = signal<Perfil | null>(null);
  private cargado?: Promise<Perfil | null>;

  /** Carga el perfil (rol) del usuario con sesión; se cachea hasta logout. */
  cargarPerfil(): Promise<Perfil | null> {
    this.cargado ??= (async () => {
      const { data } = await this.db.rpc('mi_perfil');
      const p = (data?.[0] ?? null) as Perfil | null;
      this.perfil.set(p);
      return p;
    })();
    return this.cargado;
  }

  async login(email: string, password: string) {
    const { error } = await this.db.auth.signInWithPassword({ email, password });
    if (error) throw error;
    this.cargado = undefined;
    const p = await this.cargarPerfil();
    if (!p) { await this.logout(); throw new Error('El usuario no tiene rol asignado en la tabla usuarios'); }
    return p;
  }

  async logout() {
    await this.db.auth.signOut();
    this.cargado = undefined;
    this.perfil.set(null);
  }

  tiene(...roles: Rol[]) { const r = this.perfil()?.rol; return !!r && (r === 'ADMINISTRADOR' || roles.includes(r)); }
}

/** Lanza el error de Postgres (UNIQUE, trigger, RLS) para mostrarlo tal cual. */
export function ok(res: { data: unknown; error: { message: string } | null }): any {
  if (res.error) throw new Error(res.error.message);
  return res.data;
}
