# §26 Pruebas y §27 Rendimiento — resultados reales

Ejecutadas el 30/11/2026 en el SQL Editor de Supabase (PostgreSQL 17.12) con el script `db/09_test_queries.sql`.
Las pruebas "como usuario" simulan la sesión de la app: fijan el JWT del usuario (`request.jwt.claims`) y cambian al rol `authenticated`, igual que hace PostgREST en cada petición.

## 26.1 Pruebas funcionales

| ID | Descripción | Resultado esperado | Resultado obtenido | Estado |
|---|---|---|---|---|
| PF01 | Registrar paciente con documento único | Paciente guardado correctamente | Paciente insertado (id 9, documento 1999000111) y su historia clínica abierta por trigger | Pass |
| PF02 | Registrar paciente con documento duplicado | Error: violación de UNIQUE | `ERROR 23505: duplicate key value violates unique constraint "uq_pacientes_documento" — Key (documento)=(1010101010) already exists` | Pass |
| PF03 | Agendar cita con médico disponible | Cita registrada correctamente | Cita id 9 creada en estado PROGRAMADA | Pass |
| PF04 | Agendar cita en horario ya ocupado (mismo médico, 10 min después) | Error de solapamiento (trigger) | `ERROR P0001: Solapamiento: el médico ya tiene una cita en ese horario` (fn_validar_cita) | Pass |
| PF05 | Registrar consulta médica completa (como médico arojas) | Consulta + diagnóstico + tratamiento guardados en una transacción | Consulta id 3 creada con 1 diagnóstico, 1 tratamiento y 1 medicamento; la cita pasó a ATENDIDA | Pass |
| PF06 | Generar factura con servicios (2 × consulta general $60.000 + 1 × nebulización $25.000) | Factura con total calculado correctamente | Factura con `total_valor` = $145.000 = `total_factura()` | Pass |
| PF06b | Generar factura sin servicios | Error de regla de negocio | `ERROR P0001: Una factura debe tener al menos un servicio` | Pass |
| PF07 | Consultar historia clínica del paciente 1 | Cronología completa | Fila con fecha, profesional (Andrés Rojas), diagnóstico J02.9 Faringitis aguda, tratamiento y medicamento (Acetaminofén 500 mg c/8 horas) | Pass |

## 26.2 Pruebas de seguridad (RLS)

| ID | Escenario | Resultado esperado | Resultado obtenido | Estado |
|---|---|---|---|---|
| PS01 | Médico lmartinez consulta la historia del paciente 2, a quien NO atiende | RLS bloquea → 0 filas | 0 filas (control: el médico arojas, que sí lo atiende, ve 1 fila) | Pass |
| PS02 | Paciente mlopez intenta ver facturas del paciente 2 | RLS bloquea → 0 filas | 0 filas (control: ve 1 factura propia) | Pass |
| PS03 | Recepcionista lee y borra auditoria_log | 0 filas / error de permisos | SELECT → 0 filas; DELETE → `ERROR 42501: permission denied for table auditoria_log` | Pass |
| PS04 | Facturador intenta registrar una consulta médica | Error de permisos o RLS | `ERROR 42501: new row violates row-level security policy for table "consultas"` | Pass |
| PS05 | Usuario sin sesión (rol anon) consulta pacientes | Sin acceso | `ERROR 42501: permission denied for table pacientes` | Pass |

## 26.3 Pruebas de integridad referencial

| ID | Prueba | Resultado esperado | Resultado obtenido | Estado |
|---|---|---|---|---|
| PI01 | Insertar cita con id_paciente inexistente (9999) | Violación de FK | `ERROR 23503: insert or update on table "citas" violates foreign key constraint "citas_id_paciente_fkey"` | Pass |
| PI02 | Asignar estado inválido 'PERDIDA' a una cita | Rechazo | `ERROR P0001: Cambio de estado no permitido: ATENDIDA → PERDIDA` (el trigger actúa antes que `ck_citas_estado`) | Pass |
| PI03 | Pasar una cita de CANCELADA a ATENDIDA | Rechazo (flujo de estados) | `ERROR P0001: Cambio de estado no permitido: CANCELADA → ATENDIDA` | Pass |
| PI04 | Eliminar una factura pagada | Rechazo: debe anularse | `ERROR P0001: La factura 1 está pagada: no se elimina, se anula` | Pass |
| PI05 | Agendar cita con un profesional inactivo | Rechazo | `ERROR P0001: El profesional está inactivo y no puede recibir nuevas citas` | Pass |

**Resultado: 20 de 20 pruebas aprobadas.**

## 23.4 Ejemplo de registros de auditoría (generados por las pruebas)

| Fecha | Tabla | Operación | Registro | Usuario app | Antes → después |
|---|---|---|---|---|---|
| 2026-11-30 18:21:01 | facturas | INSERT | 3 | facturador | — |
| 2026-11-30 18:21:01 | facturas | UPDATE | 3 | facturador | total_valor 0 → 145000 |
| 2026-11-30 18:20:50 | citas | UPDATE | 4 | arojas | estado PROGRAMADA → CONFIRMADA |
| 2026-11-30 18:20:50 | citas | UPDATE | 4 | arojas | estado CONFIRMADA → ATENDIDA |
| 2026-11-30 18:20:50 | diagnosticos | INSERT | 3 | arojas | — |

Cada fila guarda además `valor_antes` y `valor_despues` completos en JSONB y la IP del cliente cuando la petición llega por la API.

---

## 27. Análisis de rendimiento y optimización

**Metodología:** se cargaron datos masivos (50.009 pacientes, 50.010 citas y 50.003 consultas), se ejecutó `ANALYZE` y se midió cada consulta con `EXPLAIN ANALYZE`, primero sin índice (se eliminaron con `DROP INDEX`) y luego con el índice recreado. Al terminar se restauraron los datos de prueba con `08_seed.sql`.

### Q1 — Buscar paciente por documento
```sql
EXPLAIN ANALYZE SELECT * FROM pacientes WHERE documento = 'X25000';
```
| | Plan | Costo | Tiempo de ejecución |
|---|---|---|---|
| Sin índice | Seq Scan on pacientes — Rows Removed by Filter: 50.008 | 0.00..1141.11 | 7,755 ms |
| Con índice | Index Scan using uq_pacientes_documento | 0.29..2.51 | 1,623 ms |

### Q2 — Agenda del día de un médico
```sql
EXPLAIN ANALYZE SELECT * FROM citas
WHERE id_profesional = 1 AND fecha_hora >= '2025-06-10' AND fecha_hora < '2025-06-11';
```
| | Plan | Costo | Tiempo de ejecución |
|---|---|---|---|
| Sin índice | Seq Scan on citas — Rows Removed by Filter: 49.997 | 0.00..1292.18 | 8,976 ms |
| Con índice | Index Scan using idx_citas_fecha_hora | 0.29..8.36 | 1,254 ms |

### Q3 — Historia clínica de un paciente
```sql
EXPLAIN ANALYZE SELECT * FROM consultas WHERE id_paciente = 25010;
```
| | Plan | Costo | Tiempo de ejecución |
|---|---|---|---|
| Sin índice | Seq Scan on consultas — Rows Removed by Filter: 50.002 | 0.00..1042.04 | 8,540 ms |
| Con índice | Index Scan using idx_consultas_paciente | 0.29..2.51 | 1,215 ms |

### Conclusión

| Consulta | Sin índice | Con índice | Mejora en tiempo | Reducción de costo estimado |
|---|---|---|---|---|
| Q1 paciente por documento | 7,755 ms | 1,623 ms | 79 % | 99,8 % |
| Q2 agenda del día | 8,976 ms | 1,254 ms | 86 % | 99,4 % |
| Q3 historia clínica | 8,540 ms | 1,215 ms | 86 % | 99,8 % |

Sin índice PostgreSQL recorre las ~50.000 filas para devolver una sola (Seq Scan); con índice va directo a la fila (Index Scan). El costo estimado del planificador baja más de 99 %. El tiempo medido baja entre 79 % y 86 %; no baja tanto como el costo porque con tablas de este tamaño una parte fija del tiempo es la sobrecarga de la consulta. La diferencia crece con el volumen: una clínica con años de historia tendría millones de consultas y el recorrido completo pasaría de milisegundos a segundos.

Hallazgo adicional: `idx_pacientes_documento` resulta redundante, porque la restricción `UNIQUE (documento)` ya crea un índice y el planificador usa ese (`uq_pacientes_documento`). Se puede eliminar sin perder rendimiento.
