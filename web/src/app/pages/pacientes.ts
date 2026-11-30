import { Component, OnInit, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { MENSAJES, Pagina } from '../core/pagina';
import { ok } from '../core/supabase.service';

const VACIO = { id_paciente: 0, tipo_doc: 'CC', documento: '', nombre: '', apellido: '', fecha_nac: '', telefono: '', email: '', direccion: '', antecedentes: '' };

@Component({
  selector: 'app-pacientes',
  imports: [FormsModule],
  template: `
    <h2>Pacientes</h2>
    ${MENSAJES}
    @if (puedeEditar) {
      <form class="card grid" (ngSubmit)="guardar()">
        <h3>{{ form.id_paciente ? 'Editar paciente' : 'Registrar paciente' }}</h3>
        <label>Tipo doc
          <select name="tipo_doc" [(ngModel)]="form.tipo_doc">
            @for (t of ['CC','TI','CE','RC','PA']; track t) { <option>{{ t }}</option> }
          </select>
        </label>
        <label>Documento <input name="documento" [(ngModel)]="form.documento" required></label>
        <label>Nombre <input name="nombre" [(ngModel)]="form.nombre" required></label>
        <label>Apellido <input name="apellido" [(ngModel)]="form.apellido" required></label>
        <label>Fecha nacimiento <input type="date" name="fecha_nac" [(ngModel)]="form.fecha_nac" required></label>
        <label>Teléfono <input name="telefono" [(ngModel)]="form.telefono"></label>
        <label>Email <input type="email" name="email" [(ngModel)]="form.email"></label>
        <label>Dirección <input name="direccion" [(ngModel)]="form.direccion"></label>
        <label class="ancho">Antecedentes <textarea name="antecedentes" [(ngModel)]="form.antecedentes"></textarea></label>
        <div class="ancho acciones">
          <button>Guardar</button>
          @if (form.id_paciente) { <button type="button" class="sec" (click)="limpiar()">Cancelar</button> }
        </div>
      </form>
    }
    <div class="card">
      <div class="filtros">
        <input placeholder="Buscar por documento o nombre" [(ngModel)]="q" (keyup.enter)="cargar()">
        <button (click)="cargar()">Buscar</button>
        <label class="check"><input type="checkbox" [(ngModel)]="inactivos" (change)="cargar()"> Ver inactivos</label>
      </div>
      <table>
        <tr><th>Documento</th><th>Nombre</th><th>Nacimiento</th><th>Teléfono</th><th>Estado</th>@if (puedeEditar) {<th></th>}</tr>
        @for (p of lista(); track p.id_paciente) {
          <tr>
            <td>{{ p.tipo_doc }} {{ p.documento }}</td><td>{{ p.nombre }} {{ p.apellido }}</td>
            <td>{{ p.fecha_nac }}</td><td>{{ p.telefono }}</td>
            <td><span class="tag">{{ p.estado ? 'Activo' : 'Inactivo' }}</span></td>
            @if (puedeEditar) {
              <td class="acciones">
                <button class="sec" (click)="editar(p)">Editar</button>
                <button class="sec" (click)="cambiarEstado(p)">{{ p.estado ? 'Desactivar' : 'Activar' }}</button>
              </td>
            }
          </tr>
        } @empty { <tr><td colspan="6">Sin resultados</td></tr> }
      </table>
    </div>
  `,
})
export class Pacientes extends Pagina implements OnInit {
  limpiar() { this.form = { ...VACIO }; }
  form: any = { ...VACIO };
  lista = signal<any[]>([]);
  q = ''; inactivos = false;
  puedeEditar = this.sb.tiene('RECEPCIONISTA');

  ngOnInit() { this.cargar(); }

  cargar() {
    return this.run(async () => {
      let consulta = this.db.from('pacientes').select('*').order('apellido').limit(200);
      if (!this.inactivos) consulta = consulta.eq('estado', true);
      const q = this.q.trim().replace(/[,()]/g, '');
      if (q) consulta = consulta.or(`documento.ilike.%${q}%,nombre.ilike.%${q}%,apellido.ilike.%${q}%`);
      this.lista.set(ok(await consulta));
    });
  }

  editar(p: any) { this.form = { ...VACIO, ...p }; window.scrollTo(0, 0); }

  guardar() {
    const { id_paciente, ...datos } = this.form;
    for (const k of Object.keys(datos)) if (datos[k] === '') datos[k] = null;
    delete datos.estado;
    return this.run(async () => {
      ok(id_paciente
        ? await this.db.from('pacientes').update(datos).eq('id_paciente', id_paciente)
        : await this.db.from('pacientes').insert(datos));
      this.form = { ...VACIO };
      await this.cargar();
    }, 'Paciente guardado');
  }

  cambiarEstado(p: any) {
    return this.run(async () => {
      ok(await this.db.from('pacientes').update({ estado: !p.estado }).eq('id_paciente', p.id_paciente));
      await this.cargar();
    }, 'Estado actualizado');
  }
}
