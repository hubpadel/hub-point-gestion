do $test$
declare b bigint:=-(floor(random()*1000000000000)+100)::bigint;
begin
 begin
 insert into public.jugadores(id,nombre,telefono) values
 (b,'TEST PREMIOS UNO','9991110000'),(b-1,'TEST PREMIOS DOS','9991110000'),
 (b-2,'TEST PREMIOS UNO','9991110000'),
 (b-3,'TEST PREMIOS AMBIGUO','9992220000'),(b-4,'TEST PREMIOS AMBIGUO','9993330000'),
 (b-5,'TEST PREMIOS INCOMPLETO',null),(b-6,'TEST PREMIOS INCOMPLETO','9994440000');
 if point_logros.premios_jugador(null,'9991110000','TEST PREMIOS UNO')<>b-2 then raise exception 'Duplicado equivalente no resolvió';end if;
 if point_logros.premios_jugador(null,'9991110000','TEST PREMIOS DOS')<>b-1 then raise exception 'Mezcló contactos compartidos';end if;
 if point_logros.premios_jugador(null,'9991110000','OTRO') is not null then raise exception 'Adivinó teléfono compartido';end if;
 if point_logros.premios_jugador(null,null,'TEST PREMIOS AMBIGUO') is not null then raise exception 'Mezcló homónimos con distintos teléfonos';end if;
 if point_logros.premios_jugador(null,null,'TEST PREMIOS INCOMPLETO')<>b-6 then raise exception 'No eligió ficha completa equivalente';end if;
 if exists(select 1 from point_logros.premios_puntos('2026-12-01') group by jugador_id,clave having jugador_id is not null and count(*)>1) then raise exception 'Punto duplicado';end if;
 if has_function_privilege('anon','public.hub_premios_entregar(bigint,date,text)','EXECUTE') then raise exception 'Recepción puede otorgar premios';end if;
 raise sqlstate 'ZX001' using message='Revertir datos de prueba';
 exception when sqlstate 'ZX001' then null;
 end;
end $test$;
select 'OK identificación, duplicados, teléfonos compartidos, homónimos, conteo único y permisos' validacion;