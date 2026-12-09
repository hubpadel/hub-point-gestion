-- Prueba transaccional: todas las filas de prueba se revierten al finalizar.
do $test$
declare v bigint; m date:=date_trunc('month',(now() at time zone 'America/Argentina/Buenos_Aires'))::date; i int; n int; rental uuid; previous text;
begin
 previous:=current_setting('request.jwt.claim.sub',true);
 perform set_config('request.jwt.claim.sub',(select u.id::text from auth.users u join point_logros.accesos a on a.email=lower(u.email) where u.email_confirmed_at is not null limit 1),true);
 if not point_logros.hub_logros_es_admin() then raise exception 'No hay administrador de prueba';end if;
 begin
 v:=-(floor(random()*1000000000000)+1)::bigint;
 insert into public.jugadores(id,nombre,telefono) values(v,'PRUEBA TRANSACCIONAL PREMIOS',null);
 for i in 1..9 loop
 rental:=gen_random_uuid();
 perform public.hub_premios_registrar(rental,v,m,'Alquiler','test-reserva-'||i);
 end loop;
 select count(*) into n from point_logros.premios_puntos(m) where jugador_id=v;
 if n<>9 then raise exception 'Se esperaban 9 puntos, se obtuvieron %',n;end if;
 begin perform public.hub_premios_entregar(v,m,'Prueba');raise exception 'Permitió entregar con 9 puntos';exception when others then if sqlerrm<>'El jugador todavía no tiene 10 puntos en ese mes' then raise;end if;end;
 perform public.hub_premios_registrar(gen_random_uuid(),v,m,'Abono de clases','ignored');
 select count(*) into n from point_logros.premios_puntos(m) where jugador_id=v;
 if n<>10 then raise exception 'Se esperaban 10 puntos, se obtuvieron %',n;end if;
 begin perform public.hub_premios_registrar(gen_random_uuid(),v,m,'Abono de clases','ignored again');raise exception 'Duplicó abono';exception when others then if sqlerrm<>'Ese punto ya está registrado. Revisá el detalle del mes' then raise;end if;end;
 begin perform public.hub_premios_registrar(gen_random_uuid(),v,m,'Alquiler',' TEST-RESERVA-1 ');raise exception 'Duplicó reserva';exception when others then if sqlerrm<>'Ese punto ya está registrado. Revisá el detalle del mes' then raise;end if;end;
 perform public.hub_premios_entregar(v,m,'Premio de prueba');
 begin perform public.hub_premios_entregar(v,m,'Otra entrega');raise exception 'Duplicó premio';exception when others then if sqlerrm<>'El premio de este mes ya fue registrado' then raise;end if;end;
 perform public.hub_premios_anular(rental,'Prueba de anulación');
 select count(*) into n from point_logros.premios_puntos(m) where jugador_id=v;
 if n<>9 then raise exception 'No descontó anulación';end if;
 if not exists(select 1 from point_logros.premios_entregas where jugador_id=v and mes=m) then raise exception 'Perdió historial del premio';end if;
 perform public.hub_premios_registrar(gen_random_uuid(),v,m,'Abono de cancha','mes');
 if (select count(*) from point_logros.premios_puntos((m+interval '1 month')::date) where jugador_id=v)<>0 then raise exception 'Puntos pasaron al siguiente mes';end if;
 if has_function_privilege('anon','public.hub_premios_panel(date)','EXECUTE') then raise exception 'Anon tiene acceso';end if;
 perform set_config('request.jwt.claim.sub','',true);
 begin perform public.hub_premios_panel(m);raise exception 'Sin usuario accedió';exception when insufficient_privilege then null;end;
 raise sqlstate 'ZX001' using message='rollback de fixtures correcto';
 exception when sqlstate 'ZX001' then null;
 end;
 
end $test$;
select 1 as pruebas_pasaron;