import { Component, computed, inject } from '@angular/core';
import { Router, RouterLink, RouterLinkActive, RouterOutlet } from '@angular/router';
import { Rol, SupabaseService } from './core/supabase.service';

const MENU: { ruta: string; texto: string; icono: string; roles: Rol[] }[] = [
  { ruta: '/', texto: 'Inicio', icono: '⌂', roles: ['ADMINISTRADOR','MEDICO','RECEPCIONISTA','FACTURADOR','PACIENTE','ENFERMERO'] },
  { ruta: '/pacientes', texto: 'Pacientes', icono: '☺', roles: ['ADMINISTRADOR','RECEPCIONISTA','MEDICO','FACTURADOR','ENFERMERO'] },
  { ruta: '/profesionales', texto: 'Profesionales', icono: '✚', roles: ['ADMINISTRADOR','RECEPCIONISTA'] },
  { ruta: '/citas', texto: 'Citas', icono: '▦', roles: ['ADMINISTRADOR','RECEPCIONISTA','MEDICO','PACIENTE'] },
  { ruta: '/signos', texto: 'Signos vitales', icono: '♥', roles: ['ADMINISTRADOR','ENFERMERO'] },
  { ruta: '/consulta', texto: 'Consulta médica', icono: '✎', roles: ['ADMINISTRADOR','MEDICO'] },
  { ruta: '/historia', texto: 'Historia clínica', icono: '☰', roles: ['ADMINISTRADOR','MEDICO','PACIENTE'] },
  { ruta: '/facturacion', texto: 'Facturación', icono: '$', roles: ['ADMINISTRADOR','FACTURADOR','PACIENTE'] },
  { ruta: '/reportes', texto: 'Reportes', icono: '▤', roles: ['ADMINISTRADOR'] },
  { ruta: '/admin', texto: 'Usuarios y auditoría', icono: '⚙', roles: ['ADMINISTRADOR'] },
];

@Component({
  selector: 'app-root',
  imports: [RouterOutlet, RouterLink, RouterLinkActive],
  template: `
    @if (sb.perfil(); as p) {
      <div class="layout">
        <aside>
          <div class="marca"><span class="logo">✚</span> Salud Total</div>
          <nav>
            @for (m of menu(); track m.ruta) {
              <a [routerLink]="m.ruta" routerLinkActive="activo" [routerLinkActiveOptions]="{ exact: m.ruta === '/' }">
                <span class="ico" aria-hidden="true">{{ m.icono }}</span>{{ m.texto }}
              </a>
            }
          </nav>
          <div class="perfil">
            <span class="avatar">{{ p.username[0].toUpperCase() }}</span>
            <div><strong>{{ p.username }}</strong><small>{{ p.rol }}</small></div>
            <button class="sec" (click)="salir()" title="Cerrar sesión">Salir</button>
          </div>
        </aside>
        <main><router-outlet /></main>
      </div>
    } @else {
      <main><router-outlet /></main>
    }
  `,
})
export class App {
  protected sb = inject(SupabaseService);
  private router = inject(Router);
  protected menu = computed(() => MENU.filter(m => m.roles.includes(this.sb.perfil()?.rol as Rol)));
  async salir() { await this.sb.logout(); this.router.navigateByUrl('/login'); }
}
