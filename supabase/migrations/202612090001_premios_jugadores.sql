create table point_logros.premios_movimientos(
 id uuid primary key, jugador_id bigint not null references public.jugadores(id),fecha date not null,
 tipo text not null check(tipo in ('Alquiler','Abono de cancha','Abono de clases')),referencia text not null check(length(btrim(referencia)) between 1 and 200),
 creado_en timestamptz not null default now(),creado_por uuid not null default auth.uid(),anulado_en timestamptz,motivo_anulacion text);
create unique index premios_movimiento_unico on point_logros.premios_movimientos(jugador_id,tipo,lower(btrim(referencia))) where anulado_en is null;
create index premios_fecha on point_logros.premios_movimientos(fecha);
create table point_logros.premios_entregas(jugador_id bigint not null references public.jugadores(id),mes date not null check(extract(day from mes)=1),premio text not null,entregado_en timestamptz not null default now(),entregado_por uuid not null default auth.uid(),primary key(jugador_id,mes));
alter table point_logros.premios_movimientos enable row level security;
alter table point_logros.premios_entregas enable row level security;
revoke all on point_logros.premios_movimientos,point_logros.premios_entregas from public,anon,authenticated;
create function point_logros.premios_jugador(p_alumno uuid,p_telefono text,p_nombre text) returns bigint language plpgsql stable set search_path='' as $$
declare ids bigint[];begin
 if p_alumno is not null then select array_agg(id) into ids from public.jugadores where alumno_id=p_alumno;end if;
 if coalesce(cardinality(ids),0)=0 and coalesce(point_logros.telefono(p_telefono),'')<>'' then select array_agg(id) into ids from public.jugadores where point_logros.telefono(telefono)=point_logros.telefono(p_telefono);end if;
 if coalesce(cardinality(ids),0)=0 and coalesce(point_logros.nombre(p_nombre),'')<>'' then select array_agg(id) into ids from public.jugadores where point_logros.nombre(nombre)=point_logros.nombre(p_nombre);end if;
 if cardinality(ids)=1 then return ids[1];end if;return null;end $$;
create function point_logros.premios_puntos(p_mes date) returns table(jugador_id bigint,clave text,fecha date,tipo text,detalle text,manual_id uuid) language sql stable set search_path='' as $$
 with fechas as(select date_trunc('month',p_mes)::date inicio,(date_trunc('month',p_mes)+interval '1 month')::date fin,(now() at time zone 'America/Argentina/Buenos_Aires') ahora),
 movimientos as(
 select point_logros.premios_jugador(null,j.telefono,j.nombre) jugador_id,'abierta:'||e.id clave,e.fecha,'Cancha abierta' tipo,concat(e.tipo,' ',e.categoria,' · ',j.nombre) detalle,null::uuid manual_id
 from public.cancha_abierta_jugadores j join public.canchas_abiertas e on e.id=j.cancha_abierta_id cross join fechas f
 where e.fecha>=f.inicio and e.fecha<f.fin and e.fecha+e.hora_fin+case when e.hora_fin<=e.hora_inicio then interval '1 day' else interval '0' end<=f.ahora and j.presente and e.archivado_en is null and lower(coalesce(e.estado,'')) not like 'cancel%'
 union all
 select point_logros.premios_jugador(null,j->>'telefono',j->>'nombre'),'partido:'||p.id,a.fecha,'Partido',a.titulo||' · '||(j->>'nombre'),null::uuid
 from public.partidos p join public.planner_actividades a on a.id=p.id cross join fechas f
 cross join lateral jsonb_array_elements(p.datos->'parejas') par cross join lateral jsonb_array_elements(par->'jugadores')j
 where a.fecha>=f.inicio and a.fecha<f.fin and a.fecha+a.fin+case when a.fin<=a.inicio then interval '1 day' else interval '0' end<=f.ahora and p.archivado_en is null and par->>'estado'='Inscripta' and j->>'presencia'='Presente'
 union all
 select point_logros.premios_jugador(a.id,a.telefono,a.nombre),'abono_clases:'||f.inicio,f.inicio,'Abono de clases','Abono de clases del mes · '||a.nombre,null::uuid
 from public.pagos p join public.alumnos a on a.id=p.alumno_id cross join fechas f
 where p.tipo_pago='Mensual' and p.mes_abonado>=f.inicio and p.mes_abonado<f.fin and p.importe>0 and p.fecha_cobro<=f.ahora::date and f.inicio<=f.ahora::date
 union all
 select m.jugador_id,case when m.tipo='Abono de clases' then 'abono_clases:'||f.inicio when m.tipo='Abono de cancha' then 'abono_cancha:'||f.inicio else 'alquiler:'||lower(btrim(m.referencia)) end,m.fecha,m.tipo,m.referencia,m.id
 from point_logros.premios_movimientos m cross join fechas f where m.fecha>=f.inicio and m.fecha<f.fin and m.fecha<=f.ahora::date and m.anulado_en is null)
 select distinct on (m.jugador_id,case when m.jugador_id is null then m.detalle else '' end,m.clave) m.* from movimientos m order by m.jugador_id,case when m.jugador_id is null then m.detalle else '' end,m.clave,m.manual_id nulls first,m.fecha;
$$;
create function public.hub_premios_panel(p_mes date) returns jsonb language plpgsql security definer set search_path='' as $$
declare result jsonb;begin
 if not point_logros.hub_logros_es_admin() then raise exception 'Acceso exclusivo de administración' using errcode='42501';end if;
 if p_mes is null then raise exception 'Elegí un mes';end if;
 with puntos as materialized(select * from point_logros.premios_puntos(p_mes)),resumen as(
 select j.id,j.nombre,j.telefono,count(p.clave)::int puntos,coalesce(jsonb_agg(to_jsonb(p) order by p.fecha,p.clave) filter(where p.clave is not null),'[]') movimientos,
 e.premio,e.entregado_en from public.jugadores j left join puntos p on p.jugador_id=j.id left join point_logros.premios_entregas e on e.jugador_id=j.id and e.mes=date_trunc('month',p_mes)::date group by j.id,e.premio,e.entregado_en)
 select jsonb_build_object('mes',date_trunc('month',p_mes)::date,'jugadores',coalesce((select jsonb_agg(to_jsonb(r) order by r.puntos desc,r.nombre) from resumen r),'[]'),
 'sin_identificar',coalesce((select jsonb_agg(to_jsonb(p)) from puntos p where jugador_id is null),'[]')) into result;return result;end $$;
create function public.hub_premios_registrar(p_id uuid,p_jugador bigint,p_fecha date,p_tipo text,p_referencia text) returns void language plpgsql security definer set search_path='' as $$
begin
 if not point_logros.hub_logros_es_admin() then raise exception 'Acceso exclusivo de administración' using errcode='42501';end if;
 if p_fecha is null or p_fecha>(now() at time zone 'America/Argentina/Buenos_Aires')::date then raise exception 'Registrá una actividad realizada o un abono vigente';end if;
 insert into point_logros.premios_movimientos(id,jugador_id,fecha,tipo,referencia) values(p_id,p_jugador,p_fecha,p_tipo,case when p_tipo in ('Abono de clases','Abono de cancha') then to_char(p_fecha,'YYYY-MM') else btrim(p_referencia) end);
 exception when unique_violation then raise exception 'Ese punto ya está registrado. Revisá el detalle del mes';end $$;
create function public.hub_premios_entregar(p_jugador bigint,p_mes date,p_premio text) returns void language plpgsql security definer set search_path='' as $$
begin
 if not point_logros.hub_logros_es_admin() then raise exception 'Acceso exclusivo de administración' using errcode='42501';end if;
 if p_mes is null then raise exception 'Elegí un mes';end if;
 if length(btrim(coalesce(p_premio,'')))<1 then raise exception 'Indicá el premio entregado';end if;
 perform pg_advisory_xact_lock(hashtext('premio:'||p_jugador||':'||date_trunc('month',p_mes)::date));
 if (select count(*) from point_logros.premios_puntos(p_mes) where jugador_id=p_jugador)<10 then raise exception 'El jugador todavía no tiene 10 puntos en ese mes';end if;
 insert into point_logros.premios_entregas(jugador_id,mes,premio) values(p_jugador,date_trunc('month',p_mes)::date,btrim(p_premio));
 exception when unique_violation then raise exception 'El premio de este mes ya fue registrado';end $$;
create function public.hub_premios_anular(p_id uuid,p_motivo text) returns void language plpgsql security definer set search_path='' as $$
begin
 if not point_logros.hub_logros_es_admin() then raise exception 'Acceso exclusivo de administración' using errcode='42501';end if;
 if length(btrim(coalesce(p_motivo,'')))=0 then raise exception 'Indicá el motivo';end if;
 update point_logros.premios_movimientos set anulado_en=now(),motivo_anulacion=p_motivo where id=p_id and anulado_en is null;
 end $$;
revoke all on function public.hub_premios_panel(date),public.hub_premios_registrar(uuid,bigint,date,text,text),public.hub_premios_entregar(bigint,date,text),public.hub_premios_anular(uuid,text) from public,anon;
grant execute on function public.hub_premios_panel(date),public.hub_premios_registrar(uuid,bigint,date,text,text),public.hub_premios_entregar(bigint,date,text),public.hub_premios_anular(uuid,text) to authenticated;
revoke all on function point_logros.premios_jugador(uuid,text,text),point_logros.premios_puntos(date) from public,anon,authenticated;
