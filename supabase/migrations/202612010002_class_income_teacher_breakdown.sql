do $migration$
declare definition text;
old_sql text := 'to_jsonb(x) order by x.fecha,x.programa,x.referencia';
new_sql text := $replacement$(to_jsonb(x) || case when x.programa='Clases' then jsonb_build_object('profesor',(select coalesce(t.nombre,'Profesor sin asignar') from public.pagos p left join public.profesores t on t.id=p.profesor_id where p.id=x.referencia::uuid)) else '{}'::jsonb end) order by x.fecha,x.programa,x.referencia$replacement$;
begin
 definition:=pg_get_functiondef('point_logros.finanzas_panel(date)'::regprocedure);
 if position(old_sql in definition)=0 then raise exception 'Unexpected finance receipts query'; end if;
 execute replace(definition,old_sql,new_sql);
end $migration$;
do $migration$
declare definition text;
old_sql text := $old$to_jsonb(c)||jsonb_build_object('fecha_cobro',c.fecha) x$old$;
new_sql text := $new$to_jsonb(c)||jsonb_build_object('fecha_cobro',c.fecha)||case when c.programa='Clases' then jsonb_build_object('profesor',(select coalesce(t.nombre,'Profesor sin asignar') from public.pagos p left join public.profesores t on t.id=p.profesor_id where p.id=c.referencia::uuid)) else '{}'::jsonb end x$new$;
begin
 definition:=pg_get_functiondef('point_logros.finanzas_resumen_mensual(date)'::regprocedure);
 if position(old_sql in definition)=0 then raise exception 'Unexpected monthly receipts query'; end if;
 execute replace(definition,old_sql,new_sql);
end $migration$;