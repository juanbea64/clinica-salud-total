import { Component, OnInit, signal } from '@angular/core';
import { CurrencyPipe } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { MENSAJES, Pagina, aISO } from '../core/pagina';
import { ok } from '../core/supabase.service';

/** Cuenta filas agrupando por una clave → [{ clave, total }] ordenado desc. */
const contar = (filas: any[], clave: (f: any) => string) =>
  Object.entries(filas.reduce((m: Record<string, number>, f) => ((m[clave(f)] = (m[clave(f)] || 0) + 1), m), {}))
    .map(([k, v]) => ({ clave: k, total: v as number })).sort((a, b) => b.total - a.total);

@Component({
  selector: 'app-reportes',
  imports: [FormsModule, CurrencyPipe],
  template: `
    <h2>Reportes</h2>
    ${MENSAJES}
    <div class="card filtros">
      <label>Desde <input type="date" [(ngModel)]="desde"></label>
      <label>Hasta <input type="date" [(ngModel)]="hasta"></label>
      <button (click)="cargar()">Generar</button>
    </div>
    <div class="kpis">
      <div class="card"><small>Citas</small><strong>{{ totalCitas() }}</strong></div>
      <div class="card"><small>Pacientes atendidos</small><strong>{{ atendidos() }}</strong></div>
      <div class="card"><small>Facturado</small><strong>{{ facturado() | currency:'COP':'$':'1.0-0' }}</strong></div>
      <div class="card"><small>Por cobrar</small><strong>{{ pendiente() | currency:'COP':'$':'1.0-0' }}</strong></div>
    </div>
    <div class="dos">
      <div class="card"><h3>Citas por estado</h3>
        <table>@for (r of porEstado(); track r.clave) { <tr><td>{{ r.clave }}</td><td>{{ r.total }}</td></tr> }</table></div>
      <div class="card"><h3>Citas por profesional</h3>
        <table>@for (r of porProfesional(); track r.clave) { <tr><td>{{ r.clave }}</td><td>{{ r.total }}</td></tr> }</table></div>
      <div class="card"><h3>Diagnósticos más frecuentes</h3>
        <table>@for (r of diagnosticos(); track r.clave) { <tr><td>{{ r.clave }}</td><td>{{ r.total }}</td></tr> }</table></div>
      <div class="card"><h3>Medicamentos más formulados</h3>
        <table>@for (r of medicamentos(); track r.clave) { <tr><td>{{ r.clave }}</td><td>{{ r.total }}</td></tr> }</table></div>
    </div>
  `,
})
export class Reportes extends Pagina implements OnInit {
  desde = new Date(Date.now() - 30 * 864e5).toLocaleDateString('en-CA');
  hasta = new Date(Date.now() + 30 * 864e5).toLocaleDateString('en-CA');
  totalCitas = signal(0); atendidos = signal(0); facturado = signal(0); pendiente = signal(0);
  porEstado = signal<any[]>([]); porProfesional = signal<any[]>([]);
  diagnosticos = signal<any[]>([]); medicamentos = signal<any[]>([]);

  ngOnInit() { this.cargar(); }

  cargar() {
    const ini = aISO(this.desde + 'T00:00'), fin = aISO(this.hasta + 'T23:59:59');
    return this.run(async () => {
      const citas: any[] = ok(await this.db.from('v_agenda_medico').select('estado, profesional, id_paciente').gte('fecha_hora', ini).lte('fecha_hora', fin));
      this.totalCitas.set(citas.length);
      this.atendidos.set(new Set(citas.filter(c => c.estado === 'ATENDIDA').map(c => c.id_paciente)).size);
      this.porEstado.set(contar(citas, c => c.estado));
      this.porProfesional.set(contar(citas, c => c.profesional));

      const dx: any[] = ok(await this.db.from('diagnosticos').select('codigo_cie10, descripcion, consultas!inner(fecha_hora)')
        .gte('consultas.fecha_hora', ini).lte('consultas.fecha_hora', fin));
      this.diagnosticos.set(contar(dx, d => `${d.codigo_cie10} ${d.descripcion}`).slice(0, 10));

      const meds: any[] = ok(await this.db.from('medicamentos_rec').select('nombre, consultas!inner(fecha_hora)')
        .gte('consultas.fecha_hora', ini).lte('consultas.fecha_hora', fin));
      this.medicamentos.set(contar(meds, m => m.nombre).slice(0, 10));

      const fac: any[] = ok(await this.db.from('facturas').select('total_valor, estado_pago').eq('anulada', false).gte('fecha', ini).lte('fecha', fin));
      this.facturado.set(fac.reduce((t, f) => t + +f.total_valor, 0));
      this.pendiente.set(fac.filter(f => !f.estado_pago).reduce((t, f) => t + +f.total_valor, 0));
    });
  }
}
