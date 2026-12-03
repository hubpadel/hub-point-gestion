-- Reparto del incentivo ya calculado: 10% individual; 5% por persona en partidos conjuntos.
-- El total mensual y el egreso contabilizado se conservan. Ajustes de centavos acumulativos.
create or replace function point_logros.repartir_incentivo_partidos(p_incentivo jsonb)
returns jsonb language plpgsql immutable set search_path='' as $function$
declare
 r jsonb; filas jsonb:='[]'::jsonb; quien text;
 base_acumulada numeric:=0; comision_acumulada numeric:=0; importe_fila numeric:=0;
 compartida_acumulada numeric:=0; compartida_clari numeric:=0;
 fila_clari numeric:=0; fila_tamy numeric:=0;
 base_clari numeric:=0; base_tamy numeric:=0; base_conjunta numeric:=0;
 sola_clari numeric:=0; sola_tamy numeric:=0; conjunta_clari numeric:=0; conjunta_tamy numeric:=0;
begin
 for r in select value from jsonb_array_elements(coalesce(p_incentivo->'partidos','[]')) loop
  quien:=r->>'responsable';importe_fila:=0;fila_clari:=0;fila_tamy:=0;
  if quien in ('Clari','Tamy','Clari y Tamy') and not coalesce((r->>'archivado')::boolean,false) then
   base_acumulada:=base_acumulada+coalesce((r->>'cobrado')::numeric,0);
   importe_fila:=round(base_acumulada*0.10,2)-comision_acumulada;
   comision_acumulada:=comision_acumulada+importe_fila;
   if quien='Clari' then
    fila_clari:=importe_fila;base_clari:=base_clari+coalesce((r->>'cobrado')::numeric,0);sola_clari:=sola_clari+fila_clari;
   elsif quien='Tamy' then
    fila_tamy:=importe_fila;base_tamy:=base_tamy+coalesce((r->>'cobrado')::numeric,0);sola_tamy:=sola_tamy+fila_tamy;
   else
    base_conjunta:=base_conjunta+coalesce((r->>'cobrado')::numeric,0);
    compartida_acumulada:=compartida_acumulada+importe_fila;
    fila_clari:=round(compartida_acumulada/2,2)-compartida_clari;
    compartida_clari:=compartida_clari+fila_clari;
    fila_tamy:=importe_fila-fila_clari;
    conjunta_clari:=conjunta_clari+fila_clari;conjunta_tamy:=conjunta_tamy+fila_tamy;
   end if;
  end if;
  filas:=filas||jsonb_build_array(r||jsonb_build_object('incentivo',importe_fila,'incentivo_clari',fila_clari,'incentivo_tamy',fila_tamy));
 end loop;
 if comision_acumulada<>coalesce((p_incentivo->>'importe')::numeric,0) then raise exception 'El reparto no coincide con el incentivo mensual';end if;
 return p_incentivo||jsonb_build_object('partidos',filas,'regla_reparto','10% individual; 5% Clari y 5% Tamy cuando es conjunto',
 'redondeo','Importes en centavos; el reparto concilia con el 10% total mensual. Si queda un centavo compartido, se asigna a Clari.',
 'distribucion',jsonb_build_array(
 jsonb_build_object('responsable','Clari','base_individual',base_clari,'base_compartida',base_conjunta,'incentivo_individual',sola_clari,'incentivo_compartido',conjunta_clari,'importe',sola_clari+conjunta_clari),
 jsonb_build_object('responsable','Tamy','base_individual',base_tamy,'base_compartida',base_conjunta,'incentivo_individual',sola_tamy,'incentivo_compartido',conjunta_tamy,'importe',sola_tamy+conjunta_tamy)));
end $function$;
revoke all on function point_logros.repartir_incentivo_partidos(jsonb) from public;
grant execute on function point_logros.repartir_incentivo_partidos(jsonb) to authenticated;
do $migration$
declare definition text;
 old_return text := $old$return jsonb_build_object('porcentaje',10,'base',base,'importe',round(base*0.10,2),'sin_asignar',sin_asignar,'partidos',rows);$old$;
 new_return text := $new$return point_logros.repartir_incentivo_partidos(jsonb_build_object('porcentaje',10,'base',base,'importe',round(base*0.10,2),'sin_asignar',sin_asignar,'partidos',rows));$new$;
begin
 definition:=pg_get_functiondef('point_logros.incentivo_partidos(date)'::regprocedure);
 if position(old_return in definition)=0 then raise exception 'Unexpected incentive definition';end if;
 execute replace(definition,old_return,new_return);
end $migration$;
