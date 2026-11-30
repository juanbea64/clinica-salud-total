import { Component, OnInit, signal } from '@angular/core';
import { DatePipe } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { MENSAJES, Pagina, aISO } from '../core/pagina';
import { ok } from '../core/supabase.service';

const hoy = () => new Date().toLocaleDateString('en-CA'); // yyyy-mm-dd local

@Component({
  selector: 'app-citas',
  imports: [FormsModule, DatePipe],
  template: `
    <h2>Citas</h2>
    ${MENSAJES}
    @if (puedeAgendar) {
      <div class="dos">
        <form class="card grid" (ngSubmit)="guardar()">
          <h3>{{ form.id_cita ? 'Reprogramar cita #' + form.id_cita : 'Agendar cita' }}</h3>
          <label class="ancho">Paciente
            <select name="pac" [(ngModel)]="form.id_paciente" required>
              @for (p of pacientes(); track p.id_paciente) { <option [ngValue]="p.id_paciente">{{ p.documento }} — {{ p.nombre }} {{ p.apellido }}</option> }
            </select>
          </label>
          <label>Especialidad
            <select name="esp" [(ngModel)]="form.id_especialidad" (ngModelChange)="form.id_profesional = null">
              @for (e of especialidades(); track e.id_especialidad) { <option [ngValue]="e.id_especialidad">{{ e.nombre }}</option> }
            </select>
          </label>
          <label>Médico
            <select name="prof" [(ngModel)]="form.id_profesional" (ngModelChange)="$event && cargarFranjas()" required>
              @for (m of medicosDe(form.id_especialidad); track m.id_profesional) { <option [ngValue]="m.id_profesional">{{ m.nombre }} {{ m.apellido }}</option> }
            </select>
          </label>
          <label>Fecha y hora <input type="datetime-local" name="fh" step="1800" [(ngModel)]="form.fecha_hora" required></label>
          <label>Motivo <input name="motivo" [(ngModel)]="form.motivo_consulta"></label>
          <div class="ancho acciones">
            <button type="button" class="sec" (click)="verificar()">Verificar disponibilidad</button>
            <button>{{ form.id_cita ? 'Guardar cambios' : 'Agendar' }}</button>
            @if (form.id_cita) { <button type="button" class="sec" (click)="nuevo()">Cancelar edición</button> }
          </div>
        </form>
        <div class="card">
          <h3>Franjas libres del médico</h3>
          @if (form.id_profesional) {
            <div class="franjas">
              @for (f of franjas(); track f.franja) {
                <button type="button" class="sec" (click)="usarFranja(f.franja)">{{ f.franja | date:'EEE d, h:mm a' }}</button>
              } @empty { <p>Sin franjas libres en 7 días</p> }
            </div>
          } @else { <p>Seleccione un médico</p> }
        </div>
      </div>
    }
    <div class="card">
      <div class="filtros">
        <label>Desde <input type="date" [(ngModel)]="desde" (change)="cargar()"></label>
        <label>Hasta <input type="date" [(ngModel)]="hasta" (change)="cargar()"></label>
        <select [(ngModel)]="estado" (change)="cargar()">
          <option value="">Todos los estados</option>
          @for (e of ['PROGRAMADA','CONFIRMADA','ATENDIDA','CANCELADA']; track e) { <option>{{ e }}</option> }
        </select>
      </div>
      <table>
        <tr><th>Fecha</th><th>Paciente</th><th>Profesional</th><th>Especialidad</th><th>Motivo</th><th>Estado</th><th></th></tr>
        @for (c of lista(); track c.id_cita) {
          <tr>
            <td>{{ c.fecha_hora | date:'d MMM y, h:mm a' }}</td><td>{{ c.paciente }}<br><small>{{ c.documento }}</small></td>
            <td>{{ c.profesional }}</td><td>{{ c.especialidad }}</td><td>{{ c.motivo_consulta }}</td>
            <td><span class="tag {{ c.estado }}">{{ c.estado }}</span></td>
            <td class="acciones">
              @if (puedeGestionar && c.estado === 'PROGRAMADA') { <button class="sec" (click)="confirmar(c)">Confirmar</button> }
              @if (puedeAgendar && (c.estado === 'PROGRAMADA' || c.estado === 'CONFIRMADA')) { <button class="sec" (click)="editar(c)">Reprogramar</button> }
              @if (puedeGestionar && (c.estado === 'PROGRAMADA' || c.estado === 'CONFIRMADA')) { <button class="peligro" (click)="cancelar(c)">Cancelar</button> }
            </td>
          </tr>
        } @empty { <tr><td colspan="7">Sin citas en el rango</td></tr> }
      </table>
    </div>
  `,
})
export class Citas extends Pagina implements OnInit {
  form: any = {};
  lista = signal<any[]>([]);
  pacientes = signal<any[]>([]);
  especialidades = signal<any[]>([]);
  medicos = signal<any[]>([]);
  franjas = signal<any[]>([]);
  desde = hoy(); hasta = ''; estado = '';
  puedeAgendar = this.sb.tiene('RECEPCIONISTA');
  puedeGestionar = this.sb.tiene('RECEPCIONISTA', 'MEDICO');

  async ngOnInit() {
    this.nuevo();
    await this.cargar();
    if (this.puedeAgendar) {
      this.pacientes.set(ok(await this.db.from('pacientes').select('id_paciente, documento, nombre, apellido').eq('estado', true).order('apellido')));
      this.especialidades.set(ok(await this.db.from('especialidades').select('*').order('nombre')));
      this.medicos.set(ok(await this.db.from('profesionales').select('*, prof_especialidad(id_especialidad)')
        .eq('estado', true).eq('tipo_registro', 'MEDICO').order('apellido')));
    }
  }

  medicosDe(idEsp: number | null) {
    return this.medicos().filter(m => !idEsp || m.prof_especialidad.some((pe: any) => pe.id_especialidad === idEsp));
  }

  nuevo() { this.form = { id_cita: 0, id_paciente: null, id_profesional: null, id_especialidad: null, fecha_hora: '', motivo_consulta: '' }; }

  cargar() {
    return this.run(async () => {
      let q = this.db.from('v_agenda_medico').select('*').order('fecha_hora').limit(300);
      if (this.desde) q = q.gte('fecha_hora', aISO(this.desde + 'T00:00'));
      if (this.hasta) q = q.lt('fecha_hora', aISO(this.hasta + 'T23:59:59'));
      if (this.estado) q = q.eq('estado', this.estado);
      this.lista.set(ok(await q));
      if (this.form.id_profesional) await this.cargarFranjas();
    });
  }

  async cargarFranjas() {
    this.franjas.set(ok(await this.db.from('v_disponibilidad_medico').select('franja')
      .eq('id_profesional', this.form.id_profesional).order('franja').limit(40)));
  }

  usarFranja(f: string) {
    const d = new Date(f);
    this.form.fecha_hora = new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 16);
  }

  verificar() {
    if (!this.form.id_profesional || !this.form.fecha_hora) { this.error.set('Seleccione médico y fecha'); return; }
    return this.run(async () => {
      await this.cargarFranjas();
      const libre = ok(await this.db.rpc('medico_disponible', {
        p_id_profesional: this.form.id_profesional, p_fecha_hora: aISO(this.form.fecha_hora), p_excluir_cita: this.form.id_cita || null }));
      if (!libre) throw new Error('El médico NO está disponible en ese horario');
    }, 'El médico está disponible');
  }

  guardar() {
    const { id_cita, ...f } = this.form;
    const datos = { ...f, fecha_hora: aISO(f.fecha_hora) };
    return this.run(async () => {
      // El trigger trg_validar_cita rechaza solapamientos aunque se salte la verificación
      ok(id_cita
        ? await this.db.from('citas').update(datos).eq('id_cita', id_cita)
        : await this.db.from('citas').insert(datos));
      this.nuevo();
      await this.cargar();
    }, id_cita ? 'Cita reprogramada' : 'Cita agendada');
  }

  async editar(c: any) {
    const cita: any = ok(await this.db.from('citas').select('*').eq('id_cita', c.id_cita).single());
    this.form = { id_cita: cita.id_cita, id_paciente: cita.id_paciente, id_especialidad: cita.id_especialidad,
                  id_profesional: cita.id_profesional, motivo_consulta: cita.motivo_consulta, fecha_hora: '' };
    this.usarFranja(cita.fecha_hora);
    await this.cargarFranjas();
    window.scrollTo(0, 0);
  }

  confirmar(c: any) {
    return this.run(async () => {
      ok(await this.db.from('citas').update({ estado: 'CONFIRMADA' }).eq('id_cita', c.id_cita));
      await this.cargar();
    }, 'Cita confirmada');
  }

  cancelar(c: any) {
    if (!confirm(`¿Cancelar la cita de ${c.paciente}?`)) return;
    return this.run(async () => {
      ok(await this.db.rpc('cancelar_cita', { p_id_cita: c.id_cita }));
      await this.cargar();
    }, 'Cita cancelada');
  }
}
