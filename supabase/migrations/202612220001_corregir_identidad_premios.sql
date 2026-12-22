-- Resuelve contactos compartidos por nombre + teléfono y duplicados equivalentes.
-- No modifica fichas, asistencias, cobros ni las medallas comerciales.
create or replace function point_logros.premios_jugador(p_alumno uuid,p_telefono text,p_nombre text) returns bigint
language plpgsql stable set search_path='' as $$
declare ids bigint[]; tel text:=coalesce(point_logros.telefono(p_telefono),''); nom text:=coalesce(point_logros.nombre(p_nombre),''); known_phones int; alumnos int; credited int; selected_id bigint;
begin
 if p_alumno is not null then select array_agg(id) into ids from public.jugadores where alumno_id=p_alumno;end if;
 if coalesce(cardinality(ids),0)=0 and tel<>'' and nom<>'' then
  select array_agg(id) into ids from public.jugadores where point_logros.telefono(telefono)=tel and point_logros.nombre(nombre)=nom;
 end if;
 if coalesce(cardinality(ids),0)=0 and tel<>'' then
  select array_agg(id) into ids from public.jugadores where point_logros.telefono(telefono)=tel;
  -- Un teléfono compartido sin nombre coincidente no alcanza para adjudicar puntos.
  if coalesce(cardinality(ids),0)>1 then return null;end if;
 end if;
 if coalesce(cardinality(ids),0)=0 and nom<>'' then
  select array_agg(id) into ids from public.jugadores where point_logros.nombre(nombre)=nom;
  if coalesce(cardinality(ids),0)>1 then
   select count(distinct nullif(point_logros.telefono(telefono),'')),count(distinct alumno_id) into known_phones,alumnos from public.jugadores where id=any(ids);
   if known_phones>1 or alumnos>1 or (known_phones=0 and alumnos=0) then return null;end if;
  end if;
 end if;
 if coalesce(cardinality(ids),0)=0 then return null;end if;
 select count(distinct alumno_id) into alumnos from public.jugadores where id=any(ids);
 if alumnos>1 then return null;end if;
 select count(*) into credited from public.jugadores j where j.id=any(ids) and (exists(select 1 from point_logros.premios_entregas e where e.jugador_id=j.id) or exists(select 1 from point_logros.premios_movimientos m where m.jugador_id=j.id and m.anulado_en is null));
 if credited>1 then return null;end if;
 select j.id into selected_id from public.jugadores j where j.id=any(ids)
 order by (exists(select 1 from point_logros.premios_entregas e where e.jugador_id=j.id) or exists(select 1 from point_logros.premios_movimientos m where m.jugador_id=j.id and m.anulado_en is null)) desc,(j.alumno_id is not null) desc,(nullif(point_logros.telefono(j.telefono),'') is not null) desc,j.id limit 1;
 return selected_id;
end $$;
create or replace function public.hub_premios_recepcion(p_mes date) returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb;
begin
 if p_mes is null then raise exception 'Elegí un mes';end if;
 with puntos as materialized(select * from point_logros.premios_puntos(p_mes)),
 fechas as(select date_trunc('month',p_mes)::date inicio,(date_trunc('month',p_mes)+interval '1 month')::date fin,(now() at time zone 'America/Argentina/Buenos_Aires') ahora),
 resumen as(
 select j.id,coalesce(j.nombre,'Sin nombre') nombre,j.telefono,count(p.clave)::int puntos,
 coalesce(jsonb_agg(jsonb_build_object('fecha',p.fecha,'tipo',p.tipo) order by p.fecha,p.clave) filter(where p.clave is not null),'[]'::jsonb) movimientos,
 (e.entregado_en is not null) premio_entregado
 from public.jugadores j left join puntos p on p.jugador_id=j.id
 left join point_logros.premios_entregas e on e.jugador_id=j.id and e.mes=date_trunc('month',p_mes)::date group by j.id,e.entregado_en),
 pendientes as(
 select e.fecha,'Cancha abierta'::text tipo,j.nombre,concat(e.tipo,' ',e.categoria) actividad
 from public.canchas_abiertas e join public.cancha_abierta_jugadores j on j.cancha_abierta_id=e.id cross join fechas f
 where e.fecha>=f.inicio and e.fecha<f.fin and e.fecha+e.hora_fin+case when e.hora_fin<=e.hora_inicio then interval '1 day' else interval '0' end<=f.ahora
 and e.archivado_en is null and lower(coalesce(e.estado,'')) not like 'cancel%' and not coalesce(j.presente,false)
 union all
 select a.fecha,'Partido',j->>'nombre',a.titulo
 from public.partidos p join public.planner_actividades a on a.id=p.id cross join fechas f
 cross join lateral jsonb_array_elements(p.datos->'parejas') par cross join lateral jsonb_array_elements(par->'jugadores')j
 where a.fecha>=f.inicio and a.fecha<f.fin and a.fecha+a.fin+case when a.fin<=a.inicio then interval '1 day' else interval '0' end<=f.ahora
 and p.archivado_en is null and par->>'estado'='Inscripta' and coalesce(j->>'presencia','Pendiente')='Pendiente')
 select jsonb_build_object('mes',date_trunc('month',p_mes)::date,
 'jugadores',coalesce((select jsonb_agg(to_jsonb(r) order by r.puntos desc,r.nombre) from resumen r),'[]'::jsonb),
 'sin_identificar',coalesce((select jsonb_agg(jsonb_build_object('fecha',p.fecha,'tipo',p.tipo,'detalle',p.detalle) order by p.fecha desc,p.detalle) from puntos p where p.jugador_id is null),'[]'::jsonb),
 'sin_asistencia',coalesce((select jsonb_agg(to_jsonb(p) order by p.fecha desc,p.nombre) from pendientes p),'[]'::jsonb)) into result;
 return result;
end $$;
revoke all on function point_logros.premios_jugador(uuid,text,text) from public,anon,authenticated;
revoke all on function public.hub_premios_recepcion(date) from public;
grant execute on function public.hub_premios_recepcion(date) to anon,authenticated;
