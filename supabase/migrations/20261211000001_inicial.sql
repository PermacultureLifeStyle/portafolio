-- =====================================================================
-- Migración 1: estructura inicial del portafolio
-- Cómo se aplica: pegar el archivo entero en el SQL Editor de Supabase y
-- pulsar Run. Va entre begin/commit: si algo falla, no se aplica nada.
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 1. Funciones de apoyo
-- ---------------------------------------------------------------------

-- Rellena modificado_en en cada cambio (trigger automático, no decide nada).
create function public.poner_modificado_en()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.modificado_en := now();
  return new;
end;
$$;

-- ¿El usuario conectado puede editar? Único sitio donde están los UID.
-- (Un UID no es secreto: identifica, no da acceso.)
create function public.puede_editar()
returns boolean
language sql
stable
set search_path = ''
as $$
  select coalesce(auth.uid() in (
    'be25048c-5a8d-4c4e-b92b-f5282100a28f'::uuid,  -- clienta
    'c26e08d5-9dbe-4aba-8201-e2a15290c04e'::uuid   -- desarrolladora
  ), false);
$$;

grant execute on function public.puede_editar() to anon, authenticated;

-- ---------------------------------------------------------------------
-- 2. Tablas
-- ---------------------------------------------------------------------

-- Servicios de la web (para el filtro). Se cambian solo con migraciones.
create table public.servicios (
  id            bigint generated always as identity primary key,
  nombre        text not null unique check (btrim(nombre) <> ''),
  creado_en     timestamptz not null default now(),
  modificado_en timestamptz not null default now()
);

-- Técnicas (etiquetas). La clienta puede ampliar la lista desde /admin.
create table public.tecnicas (
  id            bigint generated always as identity primary key,
  nombre        text not null unique check (btrim(nombre) <> ''),
  creado_en     timestamptz not null default now(),
  modificado_en timestamptz not null default now()
);

-- Fichas de proyecto (campos de FICHA_PROYECTO.md).
create table public.proyectos (
  id            bigint generated always as identity primary key,
  titulo        text not null check (btrim(titulo) <> ''),
  municipio     text not null check (btrim(municipio) <> ''),
  region        text not null check (btrim(region) <> ''),
  servicio_id   bigint not null references public.servicios (id),
  resumen       text not null check (btrim(resumen) <> '' and char_length(resumen) <= 200),
  foto_portada  text not null check (btrim(foto_portada) <> ''),  -- ruta en el bucket "fotos"
  galeria       text[] not null default '{}',                    -- rutas, en el orden de la clienta
  superficie_ha numeric check (superficie_ha > 0),
  clima         text check (clima in ('cálido', 'templado', 'frío', 'páramo')),
  anio          smallint check (anio between 1900 and 2100),
  descripcion   text,
  video_url     text check (video_url ~ '^https?://'),
  publicado     boolean not null default false,
  destacado     boolean not null default false,
  orden         integer,
  creado_en     timestamptz not null default now(),
  modificado_en timestamptz not null default now()
);

-- Qué técnicas tiene cada proyecto.
-- Borrar un proyecto borra sus enlaces; una técnica en uso no se puede borrar.
create table public.proyecto_tecnicas (
  proyecto_id   bigint not null references public.proyectos (id) on delete cascade,
  tecnica_id    bigint not null references public.tecnicas (id),
  creado_en     timestamptz not null default now(),
  modificado_en timestamptz not null default now(),
  primary key (proyecto_id, tecnica_id)
);

create index on public.proyectos (servicio_id);
create index on public.proyecto_tecnicas (tecnica_id);

-- modificado_en automático en todas las tablas
create trigger poner_modificado_en before update on public.servicios
  for each row execute function public.poner_modificado_en();
create trigger poner_modificado_en before update on public.tecnicas
  for each row execute function public.poner_modificado_en();
create trigger poner_modificado_en before update on public.proyectos
  for each row execute function public.poner_modificado_en();
create trigger poner_modificado_en before update on public.proyecto_tecnicas
  for each row execute function public.poner_modificado_en();

-- ---------------------------------------------------------------------
-- 3. Seguridad: RLS (explícita, aunque Supabase ya la activa sola)
-- ---------------------------------------------------------------------

alter table public.servicios         enable row level security;
alter table public.tecnicas          enable row level security;
alter table public.proyectos         enable row level security;
alter table public.proyecto_tecnicas enable row level security;

-- Servicios: todos leen; nadie escribe desde la web.
create policy "todos leen servicios" on public.servicios
  for select to anon, authenticated using (true);

-- Técnicas: todos leen; las editoras escriben.
create policy "todos leen tecnicas" on public.tecnicas
  for select to anon, authenticated using (true);
create policy "editoras editan tecnicas" on public.tecnicas
  for all to authenticated
  using ((select public.puede_editar())) with check ((select public.puede_editar()));

-- Proyectos: todos leen los publicados; las editoras ven y editan todos.
create policy "todos leen proyectos publicados" on public.proyectos
  for select to anon, authenticated
  using (publicado or (select public.puede_editar()));
create policy "editoras editan proyectos" on public.proyectos
  for all to authenticated
  using ((select public.puede_editar())) with check ((select public.puede_editar()));

-- Enlaces proyecto-técnica: se ven si se ve el proyecto; las editoras editan.
create policy "todos leen tecnicas de proyectos visibles" on public.proyecto_tecnicas
  for select to anon, authenticated
  using (exists (select 1 from public.proyectos p where p.id = proyecto_id));
create policy "editoras editan tecnicas de proyectos" on public.proyecto_tecnicas
  for all to authenticated
  using ((select public.puede_editar())) with check ((select public.puede_editar()));

-- ---------------------------------------------------------------------
-- 4. Permisos explícitos (el acceso automático a la API está desactivado)
-- ---------------------------------------------------------------------

grant select on public.servicios, public.tecnicas, public.proyectos, public.proyecto_tecnicas
  to anon, authenticated;
grant insert, update, delete on public.tecnicas, public.proyectos, public.proyecto_tecnicas
  to authenticated;

-- ---------------------------------------------------------------------
-- 5. Storage: bucket "fotos" (lectura pública; solo las editoras suben y borran)
-- ---------------------------------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('fotos', 'fotos', true, 5242880, array['image/jpeg', 'image/png', 'image/webp']);

create policy "editoras gestionan fotos" on storage.objects
  for all to authenticated
  using (bucket_id = 'fotos' and (select public.puede_editar()))
  with check (bucket_id = 'fotos' and (select public.puede_editar()));

-- ---------------------------------------------------------------------
-- 6. Datos iniciales
-- ---------------------------------------------------------------------

-- ⚠️ Nombres pendientes de confirmar con la clienta (FICHA_PROYECTO.md).
insert into public.servicios (nombre) values
  ('Diseños 2D-3D Permacultura y Paisajismo'),
  ('Asesoría-Gestión Proyectos Permacultura'),
  ('Cultivos ecológicos y biodinámicos'),
  ('Reforestación regenerativa'),
  ('Comunidades resilientes y ecoaldeas'),
  ('Cooperativas y asociaciones'),
  ('Old School Permaculture (formación)'),
  ('Proyectos Especiales'),
  ('Diseño web y apps');

insert into public.tecnicas (nombre) values
  ('bosque alimentario'),
  ('biodinámica'),
  ('diseño hidrológico'),
  ('asociación de cultivos'),
  ('agricultura sintrópica'),
  ('curvas de nivel');

commit;
