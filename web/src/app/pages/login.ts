import { Component, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { Router } from '@angular/router';
import { SupabaseService } from '../core/supabase.service';

@Component({
  selector: 'app-login',
  imports: [FormsModule],
  template: `
    <form class="card login" (ngSubmit)="entrar()">
      <h1>🏥 Clínica Salud Total</h1>
      <label>Correo <input type="email" name="email" [(ngModel)]="email" required autocomplete="username"></label>
      <label>Contraseña <input type="password" name="pass" [(ngModel)]="pass" required autocomplete="current-password"></label>
      @if (error()) { <p class="error">{{ error() }}</p> }
      <button [disabled]="cargando()">{{ cargando() ? 'Entrando…' : 'Iniciar sesión' }}</button>
    </form>
  `,
})
export class Login {
  private sb = inject(SupabaseService);
  private router = inject(Router);
  email = ''; pass = '';
  error = signal(''); cargando = signal(false);

  async entrar() {
    this.error.set(''); this.cargando.set(true);
    try {
      const p = await this.sb.login(this.email.trim(), this.pass);
      // Cada rol aterriza en su módulo principal
      const destino: Record<string, string> = { ADMINISTRADOR: '/admin', RECEPCIONISTA: '/citas', MEDICO: '/consulta', ENFERMERO: '/signos', FACTURADOR: '/facturacion', PACIENTE: '/' };
      this.router.navigateByUrl(destino[p.rol] ?? '/');
    } catch (e: any) {
      this.error.set(e.message === 'Invalid login credentials' ? 'Correo o contraseña incorrectos' : e.message);
    } finally { this.cargando.set(false); }
  }
}
