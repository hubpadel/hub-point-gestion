-- Synthetic regression tests; no production rows are changed.
do $test$
declare v jsonb; r jsonb; cobros numeric;total numeric;clari numeric;tamy numeric;
begin
 v:=point_logros.repartir_incentivo_partidos(jsonb_build_object('base',600000,'importe',60000,'partidos',jsonb_build_array(
 jsonb_build_object('responsable','Clari','cobrado',100000,'archivado',false),
 jsonb_build_object('responsable','Tamy','cobrado',200000,'archivado',false),
 jsonb_build_object('responsable','Clari y Tamy','cobrado',300000,'archivado',false),
 jsonb_build_object('responsable','Sin asignar','cobrado',400000,'archivado',false),
 jsonb_build_object('responsable','Clari','cobrado',500000,'archivado',true))));
 assert (v->'distribucion'->0->>'importe')::numeric=25000,'Clari individual + shared';
 assert (v->'distribucion'->1->>'importe')::numeric=35000,'Tamy individual + shared';
 assert (v->'partidos'->2->>'incentivo_clari')::numeric=15000,'5% Clari';
 assert (v->'partidos'->2->>'incentivo_tamy')::numeric=15000,'5% Tamy';
 assert (v->'partidos'->3->>'incentivo')::numeric=0,'Unassigned excluded';
 assert (v->'partidos'->4->>'incentivo')::numeric=0,'Archived excluded';
 -- Fractional cents: shares and per-match amounts must reconcile to the unchanged total.
 select jsonb_agg(jsonb_build_object('responsable',case when i%3=0 then 'Clari' when i%3=1 then 'Tamy' else 'Clari y Tamy' end,'cobrado',i::numeric/100,'archivado',false)),sum(i::numeric/100) into r,cobros from generate_series(1,100) i;
 v:=point_logros.repartir_incentivo_partidos(jsonb_build_object('base',cobros,'importe',round(cobros*.10,2),'partidos',r));
 clari:=(v->'distribucion'->0->>'importe')::numeric;tamy:=(v->'distribucion'->1->>'importe')::numeric;
 assert clari+tamy=round(cobros*.10,2),'Monthly sum';
 select sum((value->>'incentivo')::numeric) into total from jsonb_array_elements(v->'partidos');
 assert total=clari+tamy,'Per-match sum';
 assert not exists(select 1 from jsonb_array_elements(v->'partidos') p where (p->>'incentivo_clari')::numeric<0 or (p->>'incentivo_tamy')::numeric<0 or (p->>'incentivo')::numeric<>(p->>'incentivo_clari')::numeric+(p->>'incentivo_tamy')::numeric),'Non-negative reconciled match shares';
 assert abs((v->'distribucion'->0->>'incentivo_compartido')::numeric-(v->'distribucion'->1->>'incentivo_compartido')::numeric)<=.01,'Shared pool equal within cent';
 v:=point_logros.repartir_incentivo_partidos('{"base":0,"importe":0,"partidos":[]}'::jsonb);
 assert (v->'distribucion'->0->>'importe')::numeric=0 and (v->'distribucion'->1->>'importe')::numeric=0,'Empty month';
end $test$;
