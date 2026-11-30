import { Component, OnInit, signal } from '@angular/core';
import { DatePipe, JsonPipe } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { MENSAJES, Pagina } from '../core/pagina';
import { ok } from '../core/supabase.service';

const VACIO = { username: '', email: '', id_rol: null, id_profesional: null, id_paciente: null };

@Component({
  selector: 'app-admin',
  imports: [FormsModule, DatePipe, JsonPipe],
  template: `
    <h2>Usuarios, roles y auditoría</h2>
    ${MENSAJES}
    <form class="card grid" (ngSubmit)="crear()">
      <h3>Nuevo usuario</h3>
      <label>Usuario <input name="u" [(ngModel)]="form.username" required></label>
      <label>Email <input type="email" name="e" [(ngModel)]="form.email" required></label>
      <label>Rol
        <select name="r" [(ngModel)]="form.id_rol" required>
          @for (r of roles(); track r.id_rol) { <option [ngValue]="r.id_rol">{{ r.nombre }}</option> }
        </select>
      </label>
      <label>Profesional (médico/enfermero)
        <select name="pr" [(ngModel)]="form.id_profesional">
          <option [ngValue]="null">—</option>
          @for (p of profesionales(); track p.id_profesional) { <option [ngValue]="p.id_profesional">{{ p.nombre }} {{ p.apellido }}</option> }
        </select>
      </label>
      <label>Paciente (rol paciente)
        <select name="pa" [(ngModel)]="form.id_paciente">
          <option [ngValue]="null">—</option>
          @for (p of pacientes(); track p.id_paciente) { <option [ngValue]="p.id_paciente">{{ p.documento }} {{ p.nombre }} {{ p.apellido }}</option> }
        </select>
      </label>
      <p class="ancho nota">Después cree el mismo email en Supabase → Authentication → Users → Add user (con "Auto Confirm User"). Se enlaza solo.</p>
      <div class="ancho"><button>Crear usuario</button></div>
    </form>

    <div class="card">
      <table>
        <tr><th>Usuario</th><th>Email</th><th>Rol</th><th>Vínculo</th><th>Acceso</th><th>Estado</th><th></th></tr>
        @for (u of usuarios(); track u.id_usuario) {
          <tr>
            <td>{{ u.username }}</td><td>{{ u.email }}</td>
            <td>
              <select [ngModel]="u.id_rol" (ngModelChange)="cambiarRol(u, $event)">
                @for (r of roles(); track r.id_rol) { <option [ngValue]="r.id_rol">{{ r.nombre }}</option> }
              </select>
            </td>
            <td>{{ u.profesionales ? u.profesionales.nombre + ' ' + u.profesionales.apellido : u.pacientes ? u.pacientes.nombre + ' ' + u.pacientes.apellido : '—' }}</td>
            <td>{{ u.auth_uid ? '✔ enlazado' : 'pendiente en Auth' }}</td>
            <td><span class="tag">{{ u.estado ? 'Activo' : 'Inactivo' }}</span></td>
            <td><button class="sec" (click)="toggle(u)">{{ u.estado ? 'Desactivar' : 'Activar' }}</button></td>
          </tr>
        }
      </table>
    </div>

    <div class="card">
      <h3>Permisos por rol</h3>
      <table>
        <tr><th>Rol</th><th>Permisos</th></tr>
        @for (r of roles(); track r.id_rol) {
          <tr><td>{{ r.nombre }}</td><td>@for (rp of r.rol_permiso; track rp.permisos.id_permiso) { <span class="tag">{{ rp.permisos.modulo }}:{{ rp.permisos.accion }}</span> }</td></tr>
        }
      </table>
    </div>

    <div class="card">
      <h3>Auditoría (últimos 100 registros)</h3>
      <table>
        <tr><th>Fecha</th><th>Tabla</th><th>Operación</th><th>Registro</th><th>Usuario</th><th>Cambios</th></tr>
        @for (a of auditoria(); track a.id_log) {
          <tr>
            <td>{{ a.fecha_hora | date:'d MMM, h:mm:ss a' }}</td><td>{{ a.tabla }}</td><td><span class="tag">{{ a.operacion }}</span></td>
            <td>{{ a.id_registro }}</td><td>{{ a.usuarios?.username || a.usuario_bd }}</td>
            <td><details><summary>ver</summary><pre>{{ { antes: a.valor_antes, despues: a.valor_despues } | json }}</pre></details></td>
          </tr>
        }
      </table>
    </div>
  `,
})
export class Admin extends Pagina implements OnInit {
  form: any = { ...VACIO };
  usuarios = signal<any[]>([]);
  roles = signal<any[]>([]);
  profesionales = signal<any[]>([]);
  pacientes = signal<any[]>([]);
  auditoria = signal<any[]>([]);

  async ngOnInit() {
    await this.cargar();
    this.roles.set(ok(await this.db.from('roles').select('*, rol_permiso(permisos(id_permiso, modulo, accion))').order('id_rol')));
    this.profesionales.set(ok(await this.db.from('profesionales').select('id_profesional, nombre, apellido').order('apellido')));
    this.pacientes.set(ok(await this.db.from('pacientes').select('id_paciente, documento, nombre, apellido').order('apellido')));
  }

  cargar() {
    return this.run(async () => {
      this.usuarios.set(ok(await this.db.from('usuarios').select('*, profesionales(nombre, apellido), pacientes(nombre, apellido)').order('id_usuario')));
      this.auditoria.set(ok(await this.db.from('auditoria_log').select('*, usuarios(username)').order('fecha_hora', { ascending: false }).limit(100)));
    });
  }

  crear() {
    return this.run(async () => {
      ok(await this.db.from('usuarios').insert(this.form));
      this.form = { ...VACIO };
      await this.cargar();
    }, 'Usuario creado. Créelo también en Supabase Auth con el mismo email.');
  }

  cambiarRol(u: any, id_rol: number) {
    return this.run(async () => {
      ok(await this.db.from('usuarios').update({ id_rol }).eq('id_usuario', u.id_usuario));
      await this.cargar();
    }, 'Rol actualizado');
  }

  toggle(u: any) {
    return this.run(async () => {
      ok(await this.db.from('usuarios').update({ estado: !u.estado }).eq('id_usuario', u.id_usuario));
      await this.cargar();
    }, 'Estado actualizado');
  }
}
