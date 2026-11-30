import { Component, OnInit, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { MENSAJES, Pagina } from '../core/pagina';
import { ok } from '../core/supabase.service';

const VACIO = { documento: '', nombre: '', apellido: '', tipo_registro: 'MEDICO', registro_profesional: '', fecha_vinculacion: '' };

@Component({
  selector: 'app-profesionales',
  imports: [FormsModule],
  template: `
    <h2>Profesionales y especialidades</h2>
    ${MENSAJES}
    @if (esAdmin) {
      <div class="dos">
        <form class="card grid" (ngSubmit)="guardar()">
          <h3>Registrar profesional</h3>
          <label>Documento <input name="documento" [(ngModel)]="form.documento" required></label>
          <label>Tipo
            <select name="tipo" [(ngModel)]="form.tipo_registro"><option>MEDICO</option><option>ENFERMERO</option></select>
          </label>
          <label>Nombre <input name="nombre" [(ngModel)]="form.nombre" required></label>
          <label>Apellido <input name="apellido" [(ngModel)]="form.apellido" required></label>
          <label>Registro profesional <input name="registro" [(ngModel)]="form.registro_profesional" required></label>
          <label>Fecha vinculación <input type="date" name="fv" [(ngModel)]="form.fecha_vinculacion"></label>
          <div class="ancho"><button>Guardar</button></div>
        </form>
        <div class="card">
          <h3>Especialidades</h3>
          <form class="filtros" (ngSubmit)="crearEspecialidad()">
            <input name="esp" placeholder="Nueva especialidad" [(ngModel)]="nuevaEsp" required>
            <button>Agregar</button>
          </form>
          <ul>@for (e of especialidades(); track e.id_especialidad) { <li>{{ e.nombre }}</li> }</ul>
        </div>
      </div>
    }
    <div class="card">
      <table>
        <tr><th>Profesional</th><th>Tipo</th><th>Registro</th><th>Especialidades</th><th>Estado</th>@if (esAdmin) {<th>Acciones</th>}</tr>
        @for (p of lista(); track p.id_profesional) {
          <tr>
            <td>{{ p.nombre }} {{ p.apellido }}<br><small>{{ p.documento }}</small></td>
            <td>{{ p.tipo_registro }}</td><td>{{ p.registro_profesional }}</td>
            <td>@for (pe of p.prof_especialidad; track pe.id_especialidad) { <span class="tag">{{ pe.especialidades.nombre }}</span> }</td>
            <td><span class="tag">{{ p.estado ? 'Activo' : 'Inactivo' }}</span></td>
            @if (esAdmin) {
              <td class="acciones">
                <select #sel><option value="">+ especialidad</option>
                  @for (e of especialidades(); track e.id_especialidad) { <option [value]="e.id_especialidad">{{ e.nombre }}</option> }
                </select>
                <button class="sec" (click)="asignar(p.id_profesional, sel.value)">Asignar</button>
                <button class="sec" (click)="cambiarEstado(p)">{{ p.estado ? 'Desactivar' : 'Activar' }}</button>
              </td>
            }
          </tr>
        }
      </table>
    </div>
  `,
})
export class Profesionales extends Pagina implements OnInit {
  form: any = { ...VACIO };
  nuevaEsp = '';
  lista = signal<any[]>([]);
  especialidades = signal<any[]>([]);
  esAdmin = this.sb.perfil()?.rol === 'ADMINISTRADOR';

  ngOnInit() { this.cargar(); }

  cargar() {
    return this.run(async () => {
      this.lista.set(ok(await this.db.from('profesionales')
        .select('*, prof_especialidad(id_especialidad, especialidades(nombre))').order('apellido')));
      this.especialidades.set(ok(await this.db.from('especialidades').select('*').order('nombre')));
    });
  }

  guardar() {
    const datos = { ...this.form, fecha_vinculacion: this.form.fecha_vinculacion || undefined };
    return this.run(async () => {
      ok(await this.db.from('profesionales').insert(datos));
      this.form = { ...VACIO };
      await this.cargar();
    }, 'Profesional registrado');
  }

  crearEspecialidad() {
    return this.run(async () => {
      ok(await this.db.from('especialidades').insert({ nombre: this.nuevaEsp.trim() }));
      this.nuevaEsp = '';
      await this.cargar();
    }, 'Especialidad creada');
  }

  asignar(id_profesional: number, id: string) {
    if (!id) return;
    return this.run(async () => {
      ok(await this.db.from('prof_especialidad').insert({ id_profesional, id_especialidad: +id }));
      await this.cargar();
    }, 'Especialidad asignada');
  }

  cambiarEstado(p: any) {
    return this.run(async () => {
      ok(await this.db.from('profesionales').update({ estado: !p.estado }).eq('id_profesional', p.id_profesional));
      await this.cargar();
    }, 'Estado actualizado');
  }
}
