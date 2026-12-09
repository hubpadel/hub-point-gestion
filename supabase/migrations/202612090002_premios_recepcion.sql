-- Vista operativa de puntos, con los mismos permisos de consulta que Jugadores.
-- No expone finanzas, observaciones privadas ni funciones de modificación.
create function public.hub_premios_recepcion(p_mes date) returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb;
begin
 if p_mes is null then raise exception 'Elegí un mes';end if;
 with puntos as materialized(select * from point_logros.premios_puntos(p_mes)),resumen as(
 select j.id,coalesce(j.nombre,'Sin nombre') nombre,j.telefono,count(p.clave)::int puntos,
 coalesce(jsonb_agg(jsonb_build_object('fecha',p.fecha,'tipo',p.tipo) order by p.fecha,p.clave) filter(where p.clave is not null),'[]'::jsonb) movimientos,
 (e.entregado_en is not null) premio_entregado
 from public.jugadores j left join puntos p on p.jugador_id=j.id
 left join point_logros.premios_entregas e on e.jugador_id=j.id and e.mes=date_trunc('month',p_mes)::date
 group by j.id,e.entregado_en)
 select jsonb_build_object('mes',date_trunc('month',p_mes)::date,
 'jugadores',coalesce((select jsonb_agg(to_jsonb(r) order by r.puntos desc,r.nombre) from resumen r),'[]'::jsonb)) into result;
 return result;
end $$;
revoke all on function public.hub_premios_recepcion(date) from public;
grant execute on function public.hub_premios_recepcion(date) to anon,authenticated;
comment on function public.hub_premios_recepcion(date) is 'Consulta operativa de puntos de fidelidad para recepción. Sin importes ni notas privadas. Sólo lectura.';
