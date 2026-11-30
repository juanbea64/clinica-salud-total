import { Component, OnInit, computed, signal } from '@angular/core';
import { CurrencyPipe, DatePipe } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { MENSAJES, Pagina } from '../core/pagina';
import { ok } from '../core/supabase.service';

@Component({
  selector: 'app-facturacion',
  imports: [FormsModule, DatePipe, CurrencyPipe],
  template: `
    <h2>Facturación</h2>
    ${MENSAJES}
    @if (esFacturador) {
      <div class="dos">
        <form class="card" (ngSubmit)="generar()">
          <h3>Generar factura</h3>
          <label>Paciente
            <select name="pac" [(ngModel)]="idPaciente" required>
              @for (p of pacientes(); track p.id_paciente) { <option [ngValue]="p.id_paciente">{{ p.documento }} — {{ p.nombre }} {{ p.apellido }}</option> }
            </select>
          </label>
          <table>
            <tr><th>Servicio</th><th>Valor</th><th>Cant.</th></tr>
            @for (s of servicios(); track s.id_servicio) {
              @if (s.estado) {
                <tr><td>{{ s.nombre }}</td><td>{{ s.valor_base | currency:'COP':'$':'1.0-0' }}</td>
                  <td><input type="number" min="0" class="corto" [ngModel]="cant()[s.id_servicio] || 0" (ngModelChange)="setCant(s.id_servicio, $event)" [name]="'c' + s.id_servicio"></td></tr>
              }
            }
          </table>
          <p><strong>Total: {{ total() | currency:'COP':'$':'1.0-0' }}</strong></p>
          <label>Observaciones <input name="obs" [(ngModel)]="obs"></label>
          <button>Generar factura</button>
        </form>
        <div class="card">
          <h3>Servicios</h3>
          <form class="filtros" (ngSubmit)="crearServicio()">
            <input name="sn" placeholder="Nombre" [(ngModel)]="nuevo.nombre" required>
            <input name="sv" type="number" placeholder="Valor" class="corto" [(ngModel)]="nuevo.valor_base" required>
            <button>Agregar</button>
          </form>
          <ul>
            @for (s of servicios(); track s.id_servicio) {
              <li>{{ s.nombre }} — {{ s.valor_base | currency:'COP':'$':'1.0-0' }}
                <button class="sec" (click)="toggleServicio(s)">{{ s.estado ? 'Desactivar' : 'Activar' }}</button></li>
            }
          </ul>
        </div>
      </div>
    }
    <div class="card">
      <div class="filtros">
        <select [(ngModel)]="filtro" (change)="cargar()">
          <option value="">Todas</option><option value="pend">Pendientes</option><option value="pag">Pagadas</option><option value="anu">Anuladas</option>
        </select>
      </div>
      <table>
        <tr><th>#</th><th>Fecha</th><th>Paciente</th><th>Detalle</th><th>Total</th><th>Estado</th>@if (esFacturador) {<th></th>}</tr>
        @for (f of facturas(); track f.id_factura) {
          <tr>
            <td>{{ f.id_factura }}</td><td>{{ f.fecha | date:'d MMM y' }}</td>
            <td>{{ f.pacientes?.nombre }} {{ f.pacientes?.apellido }}</td>
            <td>@for (d of f.factura_detalle; track d.id_detalle) { <div>{{ d.cantidad }} × {{ d.servicios?.nombre }}</div> }<small>{{ f.observaciones }}</small></td>
            <td>{{ f.total_valor | currency:'COP':'$':'1.0-0' }}</td>
            <td><span class="tag">{{ f.anulada ? 'ANULADA' : f.estado_pago ? 'PAGADA' : 'PENDIENTE' }}</span></td>
            @if (esFacturador) {
              <td class="acciones">
                @if (!f.anulada && !f.estado_pago) { <button class="sec" (click)="pagar(f)">Marcar pagada</button> }
                @if (!f.anulada) { <button class="peligro" (click)="anular(f)">Anular</button> }
              </td>
            }
          </tr>
        } @empty { <tr><td colspan="7">Sin facturas</td></tr> }
      </table>
    </div>
  `,
})
export class Facturacion extends Pagina implements OnInit {
  esFacturador = this.sb.tiene('FACTURADOR');
  pacientes = signal<any[]>([]);
  servicios = signal<any[]>([]);
  facturas = signal<any[]>([]);
  cant = signal<Record<number, number>>({});
  total = computed(() => this.servicios().reduce((t, s) => t + (this.cant()[s.id_servicio] || 0) * s.valor_base, 0));
  idPaciente: number | null = null;
  obs = ''; filtro = '';
  nuevo: any = { nombre: '', valor_base: null };

  async ngOnInit() {
    await this.cargar();
    if (this.esFacturador) {
      this.pacientes.set(ok(await this.db.from('pacientes').select('id_paciente, documento, nombre, apellido').eq('estado', true).order('apellido')));
      await this.cargarServicios();
    }
  }

  async cargarServicios() { this.servicios.set(ok(await this.db.from('servicios').select('*').order('nombre'))); }
  setCant(id: number, v: number) { this.cant.update(c => ({ ...c, [id]: +v || 0 })); }

  cargar() {
    return this.run(async () => {
      // RLS: el paciente solo recibe sus propias facturas
      let q = this.db.from('facturas').select('*, pacientes(nombre, apellido), factura_detalle(id_detalle, cantidad, servicios(nombre))')
        .order('fecha', { ascending: false }).limit(200);
      if (this.filtro === 'pend') q = q.eq('estado_pago', false).eq('anulada', false);
      if (this.filtro === 'pag') q = q.eq('estado_pago', true);
      if (this.filtro === 'anu') q = q.eq('anulada', true);
      this.facturas.set(ok(await q));
    });
  }

  generar() {
    const items = Object.entries(this.cant()).filter(([, c]) => c > 0).map(([id, c]) => ({ id_servicio: +id, cantidad: c }));
    return this.run(async () => {
      // La función rechaza facturas sin servicios (regla de negocio)
      ok(await this.db.rpc('generar_factura', { p_id_paciente: this.idPaciente, p_items: items, p_observaciones: this.obs || null }));
      this.cant.set({}); this.obs = '';
      await this.cargar();
    }, 'Factura generada');
  }

  crearServicio() {
    return this.run(async () => {
      ok(await this.db.from('servicios').insert(this.nuevo));
      this.nuevo = { nombre: '', valor_base: null };
      await this.cargarServicios();
    }, 'Servicio creado');
  }

  toggleServicio(s: any) {
    return this.run(async () => {
      ok(await this.db.from('servicios').update({ estado: !s.estado }).eq('id_servicio', s.id_servicio));
      await this.cargarServicios();
    });
  }

  pagar(f: any) {
    return this.run(async () => {
      ok(await this.db.from('facturas').update({ estado_pago: true }).eq('id_factura', f.id_factura));
      await this.cargar();
    }, 'Factura marcada como pagada');
  }

  anular(f: any) {
    const motivo = prompt('Motivo de la anulación');
    if (!motivo) return;
    return this.run(async () => {
      ok(await this.db.rpc('anular_factura', { p_id_factura: f.id_factura, p_motivo: motivo }));
      await this.cargar();
    }, 'Factura anulada');
  }
}
