import { Component, OnInit, signal } from '@angular/core';
import { DatePipe } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { MENSAJES, Pagina } from '../core/pagina';
import { ok } from '../core/supabase.service';

@Component({
  selector: 'app-signos',
  imports: [FormsModule, DatePipe],
  template: `
    <h2>Signos vitales — citas de hoy</h2>
    ${MENSAJES}
    <div class="card">
      <table>
        <tr><th>Hora</th><th>Paciente</th><th>Médico</th><th>Estado</th><th></th></tr>
        @for (c of citas(); track c.id_cita) {
          <tr [class.sel]="sel()?.id_cita === c.id_cita">
            <td>{{ c.fecha_hora | date:'h:mm a' }}</td><td>{{ c.paciente }}</td><td>{{ c.profesional }}</td>
            <td><span class="tag {{ c.estado }}">{{ c.estado }}</span></td>
            <td>@if (c.estado === 'PROGRAMADA' || c.estado === 'CONFIRMADA') { <button class="sec" (click)="elegir(c)">Registrar</button> }</td>
          </tr>
        } @empty { <tr><td colspan="5">No hay citas hoy</td></tr> }
      </table>
    </div>
    @if (sel(); as c) {
      <form class="card grid" (ngSubmit)="guardar()">
        <h3>{{ c.paciente }} — {{ c.fecha_hora | date:'h:mm a' }}</h3>
        <label>Presión sistólica (mmHg) <input type="number" name="ps" [(ngModel)]="f.p_sistolica" required></label>
        <label>Presión diastólica (mmHg) <input type="number" name="pd" [(ngModel)]="f.p_diastolica" required></label>
        <label>Temperatura (°C) <input type="number" step="0.1" name="t" [(ngModel)]="f.p_temperatura" required></label>
        <label>Frecuencia cardiaca (lpm) <input type="number" name="fc" [(ngModel)]="f.p_frecuencia" required></label>
        <label>Peso (kg) <input type="number" step="0.1" name="peso" [(ngModel)]="f.p_peso" required></label>
        <label>Talla (cm) <input type="number" step="0.1" name="talla" [(ngModel)]="f.p_talla" required></label>
        <div class="ancho"><button>Guardar signos vitales</button></div>
      </form>
    }
  `,
})
export class Signos extends Pagina implements OnInit {
  citas = signal<any[]>([]);
  sel = signal<any>(null);
  f: any = {};

  ngOnInit() { this.cargar(); }

  cargar() {
    const ini = new Date(); ini.setHours(0, 0, 0, 0);
    const fin = new Date(ini); fin.setDate(fin.getDate() + 1);
    return this.run(async () => this.citas.set(ok(await this.db.from('v_agenda_medico').select('*')
      .gte('fecha_hora', ini.toISOString()).lt('fecha_hora', fin.toISOString()).order('fecha_hora'))));
  }

  async elegir(c: any) {
    this.sel.set(c);
    const prev: any = ok(await this.db.from('consultas').select('*').eq('id_cita', c.id_cita).maybeSingle());
    this.f = { p_id_cita: c.id_cita, p_sistolica: prev?.presion_sistolica, p_diastolica: prev?.presion_diastolica,
               p_temperatura: prev?.temperatura, p_frecuencia: prev?.frecuencia_cardiaca, p_peso: prev?.peso_kg, p_talla: prev?.talla_cm };
  }

  guardar() {
    return this.run(async () => {
      ok(await this.db.rpc('registrar_signos_vitales', this.f));
      this.sel.set(null);
    }, 'Signos vitales registrados');
  }
}
