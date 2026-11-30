# 28.4 Manual de usuario

El sistema se usa desde cualquier navegador en https://clinica-salud-total.netlify.app. Cada persona entra con su correo y contraseña; el menú de la izquierda muestra solo los módulos de su rol. Para salir, use el botón **Salir** en la parte inferior del menú.

![Figura 1. Pantalla de inicio de sesión](img/01_login.jpg)

## Recepcionista

**Agendar una cita.** En **Citas**, elija el paciente, la especialidad y el médico. A la derecha aparecen las franjas libres del médico para los próximos 7 días; haga clic en una para usarla, o escriba la fecha y hora. Pulse **Verificar disponibilidad** si quiere comprobarla y luego **Agendar**.

![Figura 2. Agenda de citas del día](img/02_recepcion_citas.jpg)

![Figura 3. Franjas libres del médico y verificación de disponibilidad](img/03_recepcion_franjas.jpg)

Si el médico ya tiene una cita a esa hora, el sistema no deja agendar y muestra el motivo:

![Figura 4. Rechazo por solapamiento de horario](img/04_recepcion_solapamiento.jpg)

**Gestionar citas.** En la tabla de citas puede filtrar por fechas y estado, y usar **Confirmar**, **Reprogramar** o **Cancelar**.

**Pacientes.** En **Pacientes** registre pacientes nuevos, búsquelos por documento o nombre, edítelos o desactívelos.

![Figura 5. Lista y registro de pacientes](img/05_recepcion_pacientes.jpg)

## Enfermero

En **Signos vitales** aparecen solo las citas de hoy. Pulse **Registrar** en la cita del paciente, escriba presión arterial, temperatura, frecuencia cardiaca, peso y talla, y pulse **Guardar signos vitales**.

![Figura 6. Registro de signos vitales](img/06_enfermero_signos.jpg)

![Figura 7. Confirmación del registro](img/07_enfermero_guardado.jpg)

## Médico

**Atender una cita.** En **Consulta médica** aparecen sus citas pendientes. Pulse **Atender**: se muestran los signos vitales tomados por enfermería. Escriba la evolución, agregue diagnósticos (código CIE-10), tratamientos, medicamentos y procedimientos con los botones **+**, y pulse **Guardar consulta completa**. La cita queda como ATENDIDA.

![Figura 8. Registro de la consulta médica](img/08_medico_consulta.jpg)

![Figura 9. Consulta guardada](img/09_medico_guardado.jpg)

**Historia clínica.** En **Historia clínica** elija un paciente para ver todas sus atenciones en orden cronológico. Solo aparecen los pacientes que usted atiende.

![Figura 10. Historia clínica del paciente](img/10_medico_historia.jpg)

## Facturador

En **Facturación** elija el paciente, escriba la cantidad de cada servicio (el total se calcula solo) y pulse **Generar factura**. En la tabla puede **Marcar pagada** o **Anular** una factura indicando el motivo; una factura pagada no se puede borrar. En el panel **Servicios** puede crear servicios nuevos o desactivarlos.

![Figura 11. Generación de factura](img/11_facturador_generar.jpg)

![Figura 12. Lista de facturas y estados](img/12_facturador_lista.jpg)

## Paciente

El paciente ve en **Inicio** sus datos y próximas citas, y puede consultar sus **Citas**, su **Historia clínica** y sus **Facturas**. Solo ve su propia información.

![Figura 13. Inicio del paciente](img/13_paciente_inicio.jpg)

![Figura 14. Facturas del paciente (solo las suyas)](img/14_paciente_facturas.jpg)

## Administrador

**Usuarios.** En **Usuarios y auditoría** se crean usuarios (usuario, correo, rol y vínculo con un profesional o paciente), se cambia el rol o se desactiva una cuenta. Después de crear el usuario, cree el mismo correo en Supabase → Authentication → Users; la columna **Acceso** cambia a "enlazado".

![Figura 15. Gestión de usuarios y roles](img/15_admin_usuarios.jpg)

**Auditoría.** Más abajo se ven los últimos 100 cambios: fecha, tabla, operación, usuario y, con **ver**, los datos antes y después.

![Figura 16. Registro de auditoría](img/16_admin_auditoria.jpg)

**Reportes.** En **Reportes** elija el rango de fechas y pulse **Generar**: total de citas, pacientes atendidos, facturado y por cobrar; citas por estado y por profesional; diagnósticos y medicamentos más frecuentes.

![Figura 17. Reportes](img/17_admin_reportes.jpg)
