import { Component, OnInit, signal } from '@angular/core';
import { DatePipe } from '@angular/common';
import { Pagina } from '../core/pagina';
import { ok } from '../core/supabase.service';

@Component({
  selector: 'app-inicio',
  imports: [DatePipe],
  template: `
    <h2>Bienvenido, {{ sb.perfil()?.username }}</h2>
    @if (paciente(); as p) {
      <div class="card">
        <h3>Mis datos</h3>
        <p>{{ p.tipo_doc }} {{ p.documento }} · {{ p.nombre }} {{ p.apellido }} · Edad: {{ edad() }} años</p>
        <p>Tel: {{ p.telefono }} · {{ p.email }}</p>
      </div>
    }
    <div class="card">
      <h3>Próximas citas</h3>
      <table>
        <tr><th>Fecha</th><th>Paciente</th><th>Profesional</th><th>Estado</th></tr>
        @for (c of citas(); track c.id_cita) {
          <tr><td>{{ c.fecha_hora | date:'EEE d MMM, h:mm a' }}</td><td>{{ c.paciente }}</td><td>{{ c.profesional }}</td><td><span class="tag">{{ c.estado }}</span></td></tr>
        } @empty { <tr><td colspan="4">Sin citas próximas</td></tr> }
      </table>
    </div>
  `,
})
export class Inicio extends Pagina implements OnInit {
  citas = signal<any[]>([]);
  paciente = signal<any>(null);
  edad = signal(0);

  async ngOnInit() {
    // RLS limita las filas según el rol (paciente: las suyas; médico: su agenda)
    this.citas.set(ok(await this.db.from('v_agenda_medico').select('*')
      .gte('fecha_hora', new Date().toISOString()).in('estado', ['PROGRAMADA','CONFIRMADA']).order('fecha_hora').limit(10)));
    const idp = this.sb.perfil()?.id_paciente;
    if (idp) {
      const p = ok(await this.db.from('pacientes').select('*').eq('id_paciente', idp).single());
      this.paciente.set(p);
      this.edad.set(ok(await this.db.rpc('calcular_edad', { p_fecha_nac: (p as any).fecha_nac })) as number);
    }
  }
}
