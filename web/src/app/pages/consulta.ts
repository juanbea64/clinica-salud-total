import { Component, OnInit, signal } from '@angular/core';
import { DatePipe } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { RouterLink } from '@angular/router';
import { MENSAJES, Pagina } from '../core/pagina';
import { ok } from '../core/supabase.service';

const nuevo = () => ({
  observaciones: '',
  diagnosticos: [{ codigo_cie10: '', descripcion: '', tipo: 'PRINCIPAL' }],
  tratamientos: [] as any[], medicamentos: [] as any[], procedimientos: [] as any[],
});

@Component({
  selector: 'app-consulta',
  imports: [FormsModule, DatePipe, RouterLink],
  template: `
    <h2>Consulta médica</h2>
    ${MENSAJES}
    <div class="card">
      <h3>Mis citas pendientes</h3>
      <table>
        <tr><th>Fecha</th><th>Paciente</th><th>Motivo</th><th>Estado</th><th></th></tr>
        @for (c of citas(); track c.id_cita) {
          <tr [class.sel]="sel()?.id_cita === c.id_cita">
            <td>{{ c.fecha_hora | date:'d MMM, h:mm a' }}</td><td>{{ c.paciente }}</td><td>{{ c.motivo_consulta }}</td>
            <td><span class="tag {{ c.estado }}">{{ c.estado }}</span></td>
            <td><button class="sec" (click)="elegir(c)">Atender</button></td>
          </tr>
        } @empty { <tr><td colspan="5">No tiene citas pendientes</td></tr> }
      </table>
    </div>

    @if (sel(); as c) {
      <form class="card" (ngSubmit)="guardar()">
        <h3>Atendiendo a {{ c.paciente }} <a [routerLink]="['/historia']" [queryParams]="{ p: c.id_paciente }">ver historia</a></h3>
        @if (signos(); as s) {
          <p class="nota">Signos vitales: PA {{ s.presion_sistolica }}/{{ s.presion_diastolica }} · T {{ s.temperatura }}°C · FC {{ s.frecuencia_cardiaca }} · {{ s.peso_kg }} kg · {{ s.talla_cm }} cm</p>
        }
        <label>Observaciones / evolución <textarea name="obs" [(ngModel)]="f.observaciones"></textarea></label>

        <h4>Diagnósticos (CIE-10) <button type="button" class="sec" (click)="f.diagnosticos.push({ codigo_cie10: '', descripcion: '', tipo: 'SECUNDARIO' })">+</button></h4>
        @for (d of f.diagnosticos; track $index) {
          <div class="fila">
            <input placeholder="Código" [(ngModel)]="d.codigo_cie10" name="dc{{$index}}" required>
            <input placeholder="Descripción" [(ngModel)]="d.descripcion" name="dd{{$index}}" required>
            <select [(ngModel)]="d.tipo" name="dt{{$index}}"><option>PRINCIPAL</option><option>SECUNDARIO</option></select>
            <button type="button" class="peligro" (click)="f.diagnosticos.splice($index, 1)">×</button>
          </div>
        }

        <h4>Tratamientos <button type="button" class="sec" (click)="f.tratamientos.push({ descripcion: '', duracion: null, unidad_duracion: 'DIAS' })">+</button></h4>
        @for (t of f.tratamientos; track $index) {
          <div class="fila">
            <input placeholder="Descripción" [(ngModel)]="t.descripcion" name="td{{$index}}" required>
            <input type="number" placeholder="Duración" [(ngModel)]="t.duracion" name="tn{{$index}}">
            <select [(ngModel)]="t.unidad_duracion" name="tu{{$index}}"><option>DIAS</option><option>SEMANAS</option><option>MESES</option></select>
            <button type="button" class="peligro" (click)="f.tratamientos.splice($index, 1)">×</button>
          </div>
        }

        <h4>Medicamentos <button type="button" class="sec" (click)="f.medicamentos.push({ nombre: '', dosis: '', frecuencia: '', duracion: '' })">+</button></h4>
        @for (m of f.medicamentos; track $index) {
          <div class="fila">
            <input placeholder="Medicamento" [(ngModel)]="m.nombre" name="mn{{$index}}" required>
            <input placeholder="Dosis" [(ngModel)]="m.dosis" name="md{{$index}}" required>
            <input placeholder="Cada (ej. 8 horas)" [(ngModel)]="m.frecuencia" name="mf{{$index}}" required>
            <input placeholder="Duración" [(ngModel)]="m.duracion" name="mu{{$index}}">
            <button type="button" class="peligro" (click)="f.medicamentos.splice($index, 1)">×</button>
          </div>
        }

        <h4>Procedimientos <button type="button" class="sec" (click)="f.procedimientos.push({ nombre: '', descripcion: '', costo: 0 })">+</button></h4>
        @for (p of f.procedimientos; track $index) {
          <div class="fila">
            <input placeholder="Procedimiento" [(ngModel)]="p.nombre" name="pn{{$index}}" required>
            <input placeholder="Descripción" [(ngModel)]="p.descripcion" name="pd{{$index}}">
            <input type="number" placeholder="Costo" [(ngModel)]="p.costo" name="pc{{$index}}">
            <button type="button" class="peligro" (click)="f.procedimientos.splice($index, 1)">×</button>
          </div>
        }
        <div class="acciones"><button>Guardar consulta completa</button><button type="button" class="sec" (click)="sel.set(null)">Cerrar</button></div>
      </form>
    }
  `,
})
export class Consulta extends Pagina implements OnInit {
  citas = signal<any[]>([]);
  sel = signal<any>(null);
  signos = signal<any>(null);
  f = nuevo();

  ngOnInit() { this.cargar(); }

  cargar() {
    // RLS: el médico solo ve sus propias citas
    return this.run(async () => this.citas.set(ok(await this.db.from('v_agenda_medico').select('*')
      .in('estado', ['PROGRAMADA', 'CONFIRMADA']).order('fecha_hora'))));
  }

  async elegir(c: any) {
    this.sel.set(c);
    this.f = nuevo();
    this.signos.set(ok(await this.db.from('consultas').select('*').eq('id_cita', c.id_cita).maybeSingle()));
  }

  guardar() {
    const c = this.sel();
    return this.run(async () => {
      // Una sola transacción en la BD: consulta + diagnósticos + tratamientos + medicamentos + procedimientos
      ok(await this.db.rpc('registrar_consulta_completa', {
        p_id_cita: c.id_cita, p_observaciones: this.f.observaciones,
        p_diagnosticos: this.f.diagnosticos, p_tratamientos: this.f.tratamientos,
        p_medicamentos: this.f.medicamentos, p_procedimientos: this.f.procedimientos,
      }));
      this.sel.set(null);
      await this.cargar();
    }, 'Consulta registrada y cita marcada como ATENDIDA');
  }
}
