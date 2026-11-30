import { Component, OnInit, inject, signal } from '@angular/core';
import { DatePipe } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { ActivatedRoute } from '@angular/router';
import { MENSAJES, Pagina } from '../core/pagina';
import { ok } from '../core/supabase.service';

@Component({
  selector: 'app-historia',
  imports: [FormsModule, DatePipe],
  template: `
    <h2>Historia clínica</h2>
    ${MENSAJES}
    @if (!esPaciente) {
      <div class="card filtros">
        <select [(ngModel)]="idPaciente" (change)="cargar()">
          <option [ngValue]="null">Seleccione un paciente</option>
          @for (p of pacientes(); track p.id_paciente) { <option [ngValue]="p.id_paciente">{{ p.documento }} — {{ p.nombre }} {{ p.apellido }}</option> }
        </select>
      </div>
    }
    @if (paciente(); as p) {
      <div class="card">
        <h3>{{ p.nombre }} {{ p.apellido }} · {{ p.tipo_doc }} {{ p.documento }}</h3>
        <p>Nacimiento: {{ p.fecha_nac }} · Antecedentes: {{ p.antecedentes || 'Ninguno registrado' }}</p>
      </div>
      @for (h of registros(); track h.id_consulta) {
        <div class="card">
          <h4>{{ h.fecha_hora | date:'d MMM y, h:mm a' }} — {{ h.profesional }}</h4>
          @if (h.presion_sistolica) {
            <p class="nota">PA {{ h.presion_sistolica }}/{{ h.presion_diastolica }} · T {{ h.temperatura }}°C · FC {{ h.frecuencia_cardiaca }} · {{ h.peso_kg }} kg · {{ h.talla_cm }} cm</p>
          }
          @if (h.observaciones) { <p>{{ h.observaciones }}</p> }
          <dl>
            <dt>Diagnósticos</dt><dd>{{ h.diagnosticos || '—' }}</dd>
            <dt>Tratamientos</dt><dd>{{ h.tratamientos || '—' }}</dd>
            <dt>Medicamentos</dt><dd>{{ h.medicamentos || '—' }}</dd>
            <dt>Procedimientos</dt><dd>{{ h.procedimientos || '—' }}</dd>
          </dl>
        </div>
      } @empty { <p class="card">Sin atenciones registradas</p> }
    }
  `,
})
export class Historia extends Pagina implements OnInit {
  private route = inject(ActivatedRoute);
  esPaciente = this.sb.perfil()?.rol === 'PACIENTE';
  idPaciente: number | null = this.esPaciente ? this.sb.perfil()!.id_paciente : Number(this.route.snapshot.queryParamMap.get('p')) || null;
  pacientes = signal<any[]>([]);
  paciente = signal<any>(null);
  registros = signal<any[]>([]);

  async ngOnInit() {
    // RLS: el médico solo lista los pacientes que atiende
    if (!this.esPaciente) this.pacientes.set(ok(await this.db.from('pacientes').select('id_paciente, documento, nombre, apellido').order('apellido')));
    if (this.idPaciente) await this.cargar();
  }

  cargar() {
    if (!this.idPaciente) { this.paciente.set(null); return; }
    return this.run(async () => {
      this.paciente.set(ok(await this.db.from('pacientes').select('*').eq('id_paciente', this.idPaciente).maybeSingle()));
      this.registros.set(ok(await this.db.from('v_historia_clinica').select('*').eq('id_paciente', this.idPaciente).order('fecha_hora', { ascending: false })));
    });
  }
}
