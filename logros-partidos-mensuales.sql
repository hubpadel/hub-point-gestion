create or replace function point_logros.partidos_mensuales(p_desde date,p_hasta date)
returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if not point_logros.hub_logros_es_admin() then raise exception 'Acceso exclusivo de administración' using errcode='42501'; end if;
 if p_desde is null or p_hasta is null or p_hasta<p_desde or p_hasta-p_desde>366 then raise exception 'Período inválido'; end if;
 return coalesce((select jsonb_agg(jsonb_build_object(
 'id',p.id,'titulo',a.titulo,'fecha',a.fecha,'hora',a.inicio,
 'responsable',coalesce(nullif(btrim(p.datos->>'armado_por'),''),'Sin asignar'),
 'parejas',(select count(*) from jsonb_array_elements(p.datos->'parejas') pareja where pareja->>'estado'='Inscripta'),
 'finalizado',p.finalizado_en is not null,'archivado',p.archivado_en is not null
 ) order by a.fecha,a.inicio,p.id) from public.partidos p join public.planner_actividades a on a.id=p.id
 where a.fecha between p_desde and p_hasta),'[]'::jsonb);
end $$;
revoke all on function point_logros.partidos_mensuales(date,date) from public,anon;
grant execute on function point_logros.partidos_mensuales(date,date) to authenticated;
create or replace function public.hub_logros_partidos_mensuales(p_desde date,p_hasta date)
returns jsonb language sql security invoker set search_path='' as $$
 select point_logros.partidos_mensuales(p_desde,p_hasta);
$$;
revoke all on function public.hub_logros_partidos_mensuales(date,date) from public,anon;
grant execute on function public.hub_logros_partidos_mensuales(date,date) to authenticated;
notify pgrst,'reload schema';