-- =====================================================================
-- Pruebas de la migración 1 (20261211000001_inicial.sql)
-- Cómo se usan: en el SQL Editor de Supabase, pegar UN bloque cada vez
-- (desde "-- PRUEBA n" hasta el siguiente) y pulsar Run.
-- Cada bloque dice qué debe salir. Hacerlos en orden: el 0 crea datos de
-- prueba (títulos que empiezan por "PRUEBA") y el último los borra.
-- =====================================================================


-- PRUEBA 0 · Preparar datos de prueba (como administradora)
-- Debe salir: 2 filas, "PRUEBA publicado" (true) y "PRUEBA borrador" (false).
insert into public.proyectos (titulo, municipio, region, servicio_id, resumen, foto_portada, publicado)
values
  ('PRUEBA publicado', 'Guasca', 'Cundinamarca', (select min(id) from public.servicios), 'Resumen de prueba', 'prueba.jpg', true),
  ('PRUEBA borrador',  'Minca',  'Magdalena',    (select min(id) from public.servicios), 'Resumen de prueba', 'prueba.jpg', false);
insert into public.proyecto_tecnicas (proyecto_id, tecnica_id)
select id, (select min(id) from public.tecnicas) from public.proyectos where titulo like 'PRUEBA%';
select titulo, publicado from public.proyectos where titulo like 'PRUEBA%' order by id;


-- PRUEBA 1 · El visitante solo ve lo publicado
-- Debe salir: 1 fila, "PRUEBA publicado".
set local role anon;
select titulo, publicado from public.proyectos;


-- PRUEBA 2 · El visitante ve servicios, técnicas y enlaces de lo publicado
-- Debe salir: servicios 9, tecnicas 6, enlaces 1.
set local role anon;
select (select count(*) from public.servicios)         as servicios,
       (select count(*) from public.tecnicas)          as tecnicas,
       (select count(*) from public.proyecto_tecnicas) as enlaces;


-- PRUEBA 3 · El visitante no puede escribir
-- Debe salir: ERROR "permission denied for table tecnicas".
set local role anon;
insert into public.tecnicas (nombre) values ('PRUEBA intrusa');


-- PRUEBA 4 · Otro usuario conectado (no la clienta) no puede escribir
-- Debe salir: ERROR "new row violates row-level security policy for table "tecnicas"".
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000000","role":"authenticated"}', true);
insert into public.tecnicas (nombre) values ('PRUEBA intrusa');


-- PRUEBA 5 · La clienta ve también lo no publicado
-- Debe salir: 2 filas, "PRUEBA publicado" y "PRUEBA borrador".
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"be25048c-5a8d-4c4e-b92b-f5282100a28f","role":"authenticated"}', true);
select titulo, publicado from public.proyectos order by id;


-- PRUEBA 6 · La clienta crea una técnica y un proyecto
-- Debe salir: 1 fila, "PRUEBA nuevo", con su técnica "PRUEBA técnica".
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"be25048c-5a8d-4c4e-b92b-f5282100a28f","role":"authenticated"}', true);
insert into public.tecnicas (nombre) values ('PRUEBA técnica');
insert into public.proyectos (titulo, municipio, region, servicio_id, resumen, foto_portada)
values ('PRUEBA nuevo', 'Guasca', 'Cundinamarca', (select min(id) from public.servicios), 'Resumen de prueba', 'prueba.jpg');
insert into public.proyecto_tecnicas (proyecto_id, tecnica_id)
values ((select id from public.proyectos where titulo = 'PRUEBA nuevo'),
        (select id from public.tecnicas where nombre = 'PRUEBA técnica'));
select p.titulo, t.nombre as tecnica
from public.proyectos p
join public.proyecto_tecnicas pt on pt.proyecto_id = p.id
join public.tecnicas t on t.id = pt.tecnica_id
where p.titulo = 'PRUEBA nuevo';


-- PRUEBA 7 · modificado_en se actualiza solo
-- Debe salir: 1 fila con modificado_en POSTERIOR a creado_en.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"be25048c-5a8d-4c4e-b92b-f5282100a28f","role":"authenticated"}', true);
update public.proyectos set resumen = 'Resumen cambiado' where titulo = 'PRUEBA borrador'
returning titulo, creado_en, modificado_en;


-- PRUEBA 7B · La desarrolladora también puede editar (ve el borrador y lo cambia)
-- Debe salir: 1 fila, "PRUEBA borrador" con resumen "Cambiado por la desarrolladora".
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c26e08d5-9dbe-4aba-8201-e2a15290c04e","role":"authenticated"}', true);
update public.proyectos set resumen = 'Cambiado por la desarrolladora' where titulo = 'PRUEBA borrador'
returning titulo, resumen;


-- PRUEBA 8 · La base rechaza un clima que no está en la lista
-- Debe salir: ERROR "violates check constraint "proyectos_clima_check"".
update public.proyectos set clima = 'tropical' where titulo = 'PRUEBA borrador';


-- PRUEBA 9 · El bucket de fotos existe y es público
-- Debe salir: 1 fila: fotos | true | 5242880 | {image/jpeg,image/png,image/webp}.
select id, public, file_size_limit, allowed_mime_types from storage.buckets where id = 'fotos';


-- PRUEBA 10 · Limpiar los datos de prueba
-- Debe salir: proyectos_prueba 0, tecnicas 6.
delete from public.proyectos where titulo like 'PRUEBA%';
delete from public.tecnicas where nombre like 'PRUEBA%';
select (select count(*) from public.proyectos where titulo like 'PRUEBA%') as proyectos_prueba,
       (select count(*) from public.tecnicas) as tecnicas;
