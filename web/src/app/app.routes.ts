import { inject } from '@angular/core';
import { CanActivateFn, Router, Routes } from '@angular/router';
import { Rol, SupabaseService } from './core/supabase.service';

/** Guard: exige sesión y uno de los roles (ADMINISTRADOR siempre pasa). */
const rol = (...roles: Rol[]): CanActivateFn => async () => {
  const sb = inject(SupabaseService);
  const router = inject(Router);
  const p = await sb.cargarPerfil();
  if (!p) return router.parseUrl('/login');
  return sb.tiene(...roles) || router.parseUrl('/');
};

export const routes: Routes = [
  { path: 'login', loadComponent: () => import('./pages/login').then(m => m.Login) },
  { path: '', canActivate: [rol('MEDICO','RECEPCIONISTA','FACTURADOR','PACIENTE','ENFERMERO')], loadComponent: () => import('./pages/inicio').then(m => m.Inicio) },
  { path: 'pacientes', canActivate: [rol('RECEPCIONISTA','MEDICO','FACTURADOR','ENFERMERO')], loadComponent: () => import('./pages/pacientes').then(m => m.Pacientes) },
  { path: 'profesionales', canActivate: [rol('RECEPCIONISTA')], loadComponent: () => import('./pages/profesionales').then(m => m.Profesionales) },
  { path: 'citas', canActivate: [rol('RECEPCIONISTA','MEDICO','PACIENTE')], loadComponent: () => import('./pages/citas').then(m => m.Citas) },
  { path: 'signos', canActivate: [rol('ENFERMERO')], loadComponent: () => import('./pages/signos').then(m => m.Signos) },
  { path: 'consulta', canActivate: [rol('MEDICO')], loadComponent: () => import('./pages/consulta').then(m => m.Consulta) },
  { path: 'historia', canActivate: [rol('MEDICO','PACIENTE')], loadComponent: () => import('./pages/historia').then(m => m.Historia) },
  { path: 'facturacion', canActivate: [rol('FACTURADOR','PACIENTE')], loadComponent: () => import('./pages/facturacion').then(m => m.Facturacion) },
  { path: 'admin', canActivate: [rol()], loadComponent: () => import('./pages/admin').then(m => m.Admin) },
  { path: 'reportes', canActivate: [rol()], loadComponent: () => import('./pages/reportes').then(m => m.Reportes) },
  { path: '**', redirectTo: '' },
];
