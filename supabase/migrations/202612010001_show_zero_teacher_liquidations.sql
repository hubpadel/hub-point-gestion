-- Keep teachers with a configured 0% visible in the private payroll report.
do $migration$
declare definition text;
begin
 definition:=pg_get_functiondef('point_logros.finanzas_panel(date)'::regprocedure);
 if position('and x.importe<>0;' in definition)=0 then raise exception 'Unexpected finance panel definition'; end if;
 execute replace(definition,'and x.importe<>0;','and (x.importe<>0 or x.programa=''Clases'');');
end $migration$;
