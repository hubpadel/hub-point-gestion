-- Edición de una clase completa en una sola transacción, con sus IDs originales.
create or replace function public.hub_clase_editar(p_original jsonb,p_fecha date,p_hora time,p_profesor uuid,p_alumnos jsonb) returns jsonb
language plpgsql security invoker set search_path='' as $$
declare ids uuid[]; n int; anchor public.clases; result jsonb;
begin
 if jsonb_typeof(p_original) is distinct from 'array' or jsonb_typeof(p_alumnos) is distinct from 'array' then raise exception 'La clase no se pudo leer. Volvé a abrirla.';end if;
 n:=jsonb_array_length(p_original);
 if n<1 or n>32 or jsonb_array_length(p_alumnos)<>n then raise exception 'La lista de jugadores no coincide con la clase original';end if;
 if p_fecha is null or p_hora is null or p_profesor is null then raise exception 'Completá fecha, horario y profesor';end if;
 if p_hora<time '08:00' or p_hora>=time '23:00' then raise exception 'Elegí un horario entre las 08:00 y las 22:00';end if;
 select array_agg(x.id order by x.id) into ids from jsonb_to_recordset(p_original) as x(id uuid);
 if cardinality(ids)<>(select count(distinct x) from unnest(ids)x) or array_position(ids,null) is not null then raise exception 'La clase contiene inscripciones repetidas';end if;
 if (select count(distinct x.id) from jsonb_to_recordset(p_alumnos) as x(id uuid,alumno_id uuid) where x.id=any(ids) and x.alumno_id is not null)<>n
 or (select count(distinct x.alumno_id) from jsonb_to_recordset(p_alumnos) as x(id uuid,alumno_id uuid))<>n then raise exception 'Elegí un jugador diferente para cada lugar de la clase';end if;
 -- Mismo orden de bloqueo que la agenda y el planner existentes.
 perform pg_advisory_xact_lock(71903142);
 perform 1 from public.clases where id=any(ids) order by id for update;
 if (select count(*) from public.clases where id=any(ids))<>n then raise exception 'La clase cambió o ya no está disponible. Actualizá y volvé a abrirla.';end if;
 select * into anchor from public.clases where id=ids[1];
 if exists(select 1 from public.clases c where c.id=any(ids) and (c.fecha,c.hora,c.profesor_id,c.grupo_id) is distinct from (anchor.fecha,anchor.hora,anchor.profesor_id,anchor.grupo_id)) then raise exception 'Seleccioná una sola clase de la agenda';end if;
 if anchor.grupo_id is null and n<>1 then raise exception 'Las inscripciones no pertenecen a una misma clase';end if;
 if anchor.grupo_id is not null and (select count(*) from public.clases c where c.grupo_id=anchor.grupo_id and c.fecha=anchor.fecha and c.hora=anchor.hora and c.profesor_id=anchor.profesor_id)<>n then raise exception 'Cambió la cantidad de jugadores. Volvé a abrir la clase.';end if;
 if exists(
 select 1 from public.clases c join jsonb_populate_recordset(null::public.clases,p_original) o on o.id=c.id
 where (c.alumno_id,c.profesor_id,c.fecha,c.hora,c.estado,c.grupo_id,c.clase_fija_id,c.importe_esperado,c.observaciones)
 is distinct from (o.alumno_id,o.profesor_id,o.fecha,o.hora,o.estado,o.grupo_id,o.clase_fija_id,o.importe_esperado,o.observaciones)) then raise exception 'Otra persona modificó esta clase. Actualizá antes de guardar.';end if;
 if exists(select 1 from public.recuperaciones_participantes where clase_id=any(ids)) then raise exception 'Esta clase tiene una recuperación vinculada. Reagendala desde Clases a recuperar para conservar su historial.';end if;
 if not exists(select 1 from public.profesores where id=p_profesor) then raise exception 'El profesor seleccionado ya no está disponible';end if;
 if exists(select 1 from jsonb_to_recordset(p_alumnos) x(id uuid,alumno_id uuid) left join public.alumnos a on a.id=x.alumno_id where a.id is null) then raise exception 'Un jugador ya no está disponible';end if;
 if exists(select 1 from public.clases c join jsonb_to_recordset(p_alumnos) x(id uuid,alumno_id uuid) on x.id=c.id join public.pagos p on p.clase_id=c.id where c.alumno_id<>x.alumno_id) then raise exception 'Un jugador que querés reemplazar tiene un pago vinculado a esta clase. Revisá ese pago en Pagos antes de cambiar el jugador.';end if;
 if exists(select 1 from public.clases c where c.id<>all(ids) and c.fecha=p_fecha and c.hora<p_hora+interval '1 hour' and c.hora+interval '1 hour'>p_hora and c.profesor_id=p_profesor and c.estado not in ('Canceló','Cancelada','Cancelado','Clase a recuperar','Recupera')) then raise exception 'El profesor ya tiene otra clase en ese día y horario';end if;
 if exists(select 1 from public.clases c join jsonb_to_recordset(p_alumnos) x(id uuid,alumno_id uuid) on x.alumno_id=c.alumno_id where c.id<>all(ids) and c.fecha=p_fecha and c.hora<p_hora+interval '1 hour' and c.hora+interval '1 hour'>p_hora and c.estado not in ('Canceló','Cancelada','Cancelado','Clase a recuperar','Recupera')) then raise exception 'Uno de los jugadores ya tiene otra clase en ese día y horario';end if;
 update public.clases c set fecha=p_fecha,hora=p_hora,profesor_id=p_profesor,alumno_id=x.alumno_id
 from jsonb_to_recordset(p_alumnos) x(id uuid,alumno_id uuid) where c.id=x.id;
 select jsonb_build_object('fecha',p_fecha,'inscripciones',jsonb_agg(to_jsonb(c) order by c.id)) into result from public.clases c where c.id=any(ids);
 return result;
end $$;
revoke all on function public.hub_clase_editar(jsonb,date,time,uuid,jsonb) from public;
grant execute on function public.hub_clase_editar(jsonb,date,time,uuid,jsonb) to anon,authenticated;
