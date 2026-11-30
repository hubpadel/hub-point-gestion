create or replace function point_logros.incentivo_partidos(p_mes date)
returns jsonb language plpgsql security invoker set search_path='' as $$
declare v_inicio date:=date_trunc('month',p_mes)::date; v_fin date:=(v_inicio+interval '1 month')::date; rows jsonb; base numeric; sin_asignar numeric;
begin
 if not point_logros.hub_logros_es_admin() then raise exception 'Acceso exclusivo de administración' using errcode='42501'; end if;
 with partidos as (
 select p.*,a.fecha,a.inicio as hora,a.titulo,
 case when lower(btrim(p.datos->>'armado_por')) in ('clari','clara') then 'Clari'
 when lower(btrim(p.datos->>'armado_por'))='tamy' then 'Tamy'
 when lower(btrim(p.datos->>'armado_por')) in ('clari y tamy','clara y tamy') then 'Clari y Tamy'
 else 'Sin asignar' end responsable,
 (select count(*) from jsonb_array_elements(p.datos->'parejas') par where par->>'estado'='Inscripta') parejas,
 coalesce((select sum(c.importe) from point_logros.finanzas_cobros c
 where c.programa='Partidos' and split_part(c.referencia,':',1)=p.id::text
 and c.fecha>=v_inicio and c.fecha<v_fin
 and exists(select 1 from jsonb_array_elements(p.datos->'parejas') par
 cross join lateral jsonb_array_elements(par->'jugadores') j
 where par->>'estado'='Inscripta' and j->>'id'=split_part(c.referencia,':',2))),0) cobrado
 from public.partidos p join public.planner_actividades a on a.id=p.id
 )
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'fecha',fecha,'hora',hora,'titulo',titulo,'responsable',responsable,
 'parejas',parejas,'archivado',archivado_en is not null,'finalizado',finalizado_en is not null,'cobrado',cobrado,
 'incentivo',case when responsable<>'Sin asignar' and archivado_en is null then round(cobrado*0.10,2) else 0 end)
 order by fecha,hora,id),'[]') into rows from partidos
 where (fecha>=v_inicio and fecha<v_fin) or cobrado<>0;
 select coalesce(sum((r->>'cobrado')::numeric) filter(where r->>'responsable'<>'Sin asignar' and not (r->>'archivado')::boolean),0),
 coalesce(sum((r->>'cobrado')::numeric) filter(where r->>'responsable'='Sin asignar' and not (r->>'archivado')::boolean),0)
 into base,sin_asignar from jsonb_array_elements(rows) r;
 return jsonb_build_object('porcentaje',10,'base',base,'importe',round(base*0.10,2),'sin_asignar',sin_asignar,'partidos',rows);
end $$;
revoke all on function point_logros.incentivo_partidos(date) from public,anon;
grant execute on function point_logros.incentivo_partidos(date) to authenticated;

do $patch$
declare def text; needle text:='return jsonb_build_object(''mes'',inicio,''generado_en'',now(),''cobros'',cobros,''costos'',costos,''gastos'',gastos,''pendientes'',pendientes);';
begin
 select pg_get_functiondef('point_logros.finanzas_panel(date)'::regprocedure) into def;
 if position(needle in def)=0 then raise exception 'La función financiera cambió, revisar antes de aplicar'; end if;
 def:=replace(def,needle,$new$
 declare incentivo jsonb:=point_logros.incentivo_partidos(inicio);
 begin
 if (incentivo->>'importe')::numeric<>0 then
 costos:=costos||jsonb_build_array(jsonb_build_object('fecha',inicio,'programa','Partidos','tipo','Incentivo',
 'concepto','Clari y Tamy · 10% de cobros de partidos','importe',(incentivo->>'importe')::numeric,
 'estado','A liquidar'));
 end if;
 return jsonb_build_object('mes',inicio,'generado_en',now(),'cobros',cobros,'costos',costos,'gastos',gastos,
 'pendientes',pendientes,'incentivo_partidos',incentivo);
 end;
 $new$);
 execute def;
end $patch$;
notify pgrst,'reload schema';
