-- =============================================================================
-- Life OS · tabla public.user_data
-- =============================================================================
-- Una fila por usuario con todos sus datos de la app en JSON. El cliente
-- (Sources/Ritmo/Services/SyncService.swift) hace exactamente esto:
--   GET  /rest/v1/user_data?select=updated_at
--   GET  /rest/v1/user_data?select=data,updated_at
--   POST /rest/v1/user_data?on_conflict=user_id
--        Prefer: resolution=merge-duplicates,return=representation
--        cuerpo: [{user_id, data, device}]      (nunca envía updated_at)
-- Nunca borra filas. Necesita que updated_at cambie en cada escritura.
--
-- Esta migración es IDEMPOTENTE y NO BORRA DATOS:
--   * si la tabla no existe, la crea;
--   * si ya existe (creada a mano desde el panel), no toca las filas: añade lo
--     que falte y deja las reglas exactamente como se describen aquí.
-- Lo único que elimina son REGLAS (políticas RLS) de esta tabla, para que no
-- quede ninguna más permisiva que las de abajo. Se avisa con NOTICE de cada una.
--
-- Vuelta atrás: no hace falta borrar nada. Si algo fallara, basta con
-- volver a crear las políticas antiguas (anótalas antes con la consulta de
-- docs/SUPABASE.md) y, si molestara alguna restricción nueva,
--   alter table public.user_data drop constraint <nombre>;
-- =============================================================================


-- 1. Tabla --------------------------------------------------------------------

create table if not exists public.user_data (
  user_id    uuid        primary key
                         references auth.users (id) on delete cascade,
  data       jsonb       not null,
  device     text,
  updated_at timestamptz not null default now()
);

-- Si la tabla ya existía, le añadimos lo que le falte (sin tocar filas).
alter table public.user_data add column if not exists device     text;
alter table public.user_data add column if not exists updated_at timestamptz default now();
alter table public.user_data alter column updated_at set default now();


-- 2. Comprobaciones de seguridad antes de seguir --------------------------------
-- Si la tabla del panel es incompatible, paramos con un mensaje claro en vez de
-- dejarla a medias. Nada de lo anterior borra datos.

do $$
declare
  t_user_id    text;
  t_data       text;
  t_updated_at text;
begin
  select pg_catalog.format_type(a.atttypid, a.atttypmod) into t_user_id
    from pg_catalog.pg_attribute a
   where a.attrelid = 'public.user_data'::regclass and a.attname = 'user_id' and not a.attisdropped;
  select pg_catalog.format_type(a.atttypid, a.atttypmod) into t_data
    from pg_catalog.pg_attribute a
   where a.attrelid = 'public.user_data'::regclass and a.attname = 'data' and not a.attisdropped;
  select pg_catalog.format_type(a.atttypid, a.atttypmod) into t_updated_at
    from pg_catalog.pg_attribute a
   where a.attrelid = 'public.user_data'::regclass and a.attname = 'updated_at' and not a.attisdropped;

  if t_user_id is distinct from 'uuid' then
    raise exception 'public.user_data.user_id es de tipo % y debe ser uuid. No se ha cambiado nada; revisa la tabla en el panel.', coalesce(t_user_id, '(no existe)');
  end if;
  if t_data is distinct from 'jsonb' then
    raise exception 'public.user_data.data es de tipo % y debe ser jsonb. No se ha cambiado nada; revisa la tabla en el panel.', coalesce(t_data, '(no existe)');
  end if;
  if t_updated_at is distinct from 'timestamp with time zone' then
    raise notice 'Aviso: public.user_data.updated_at es de tipo % (se esperaba timestamptz). Funciona, pero la app no podrá leer bien la hora.', t_updated_at;
  end if;
end
$$;

-- Columnas de más que la app no envía y que son obligatorias sin valor por
-- defecto: harían fallar cada subida. Solo se avisa; no se tocan.
do $$
declare
  col record;
begin
  for col in
    select a.attname from pg_catalog.pg_attribute a
     where a.attrelid = 'public.user_data'::regclass and a.attnum > 0 and not a.attisdropped
       and a.attname not in ('user_id', 'data', 'device', 'updated_at')
       and a.attnotnull and not a.atthasdef and a.attidentity = '' and a.attgenerated = ''
  loop
    raise notice 'Aviso: la columna public.user_data.% es obligatoria y la app no la envía; las subidas fallarán.', col.attname;
  end loop;
end
$$;


-- 3. Clave única y relación con auth.users (solo si faltan) -------------------

-- on_conflict=user_id necesita un índice único exactamente sobre user_id.
do $$
declare
  att smallint;
begin
  select a.attnum into att
    from pg_catalog.pg_attribute a
   where a.attrelid = 'public.user_data'::regclass and a.attname = 'user_id' and not a.attisdropped;

  if not exists (
    select 1 from pg_catalog.pg_index i
     where i.indrelid = 'public.user_data'::regclass
       and i.indisunique and i.indnatts = 1 and i.indkey[0] = att
       and i.indpred is null and i.indexprs is null
  ) then
    if exists (select 1 from pg_catalog.pg_constraint c
                where c.conrelid = 'public.user_data'::regclass and c.contype = 'p') then
      raise notice 'public.user_data tiene otra clave primaria; se añade una restricción única sobre user_id.';
      alter table public.user_data add constraint user_data_user_id_key unique (user_id);
    else
      alter table public.user_data add primary key (user_id);
    end if;
  end if;
end
$$;

-- Borrado en cascada: si se borra la cuenta, se borran sus datos.
do $$
declare
  fk record;
  has_cascade boolean := false;
begin
  for fk in
    select c.conname, c.confdeltype
      from pg_catalog.pg_constraint c
     where c.conrelid  = 'public.user_data'::regclass
       and c.confrelid = 'auth.users'::regclass
       and c.contype   = 'f'
  loop
    if fk.confdeltype = 'c' then
      has_cascade := true;
    else
      raise notice 'Se sustituye la relación % (sin borrado en cascada) por una con cascada.', fk.conname;
      execute pg_catalog.format('alter table public.user_data drop constraint %I', fk.conname);
    end if;
  end loop;

  if not has_cascade then
    -- NOT VALID: se aplica a escrituras nuevas sin revisar ni tocar las filas viejas.
    alter table public.user_data
      add constraint user_data_user_id_fkey
      foreign key (user_id) references auth.users (id) on delete cascade not valid;
  end if;
end
$$;


-- 4. Restricciones de tipo y tamaño ------------------------------------------
-- Se crean como NOT VALID (solo afectan a escrituras nuevas) y luego se intenta
-- validarlas. Si alguna fila antigua no las cumple, no falla: lo avisa.

alter table public.user_data drop constraint if exists user_data_data_is_object;
alter table public.user_data add  constraint user_data_data_is_object
  check (data is not null and jsonb_typeof(data) = 'object') not valid;

-- 10 MB de JSON por usuario: muy por encima de lo normal, frena abusos.
alter table public.user_data drop constraint if exists user_data_data_size;
alter table public.user_data add  constraint user_data_data_size
  check (octet_length(data::text) <= 10485760) not valid;

alter table public.user_data drop constraint if exists user_data_device_length;
alter table public.user_data add  constraint user_data_device_length
  check (device is null or char_length(device) <= 200) not valid;

do $$
declare
  con text;
begin
  foreach con in array array['user_data_user_id_fkey', 'user_data_data_is_object',
                             'user_data_data_size', 'user_data_device_length']
  loop
    if exists (select 1 from pg_catalog.pg_constraint c
                where c.conrelid = 'public.user_data'::regclass
                  and c.conname = con and not c.convalidated) then
      begin
        execute pg_catalog.format('alter table public.user_data validate constraint %I', con);
      exception when check_violation or foreign_key_violation then
        raise notice 'Hay filas antiguas que no cumplen %; la regla se aplica solo a escrituras nuevas.', con;
      end;
    end if;
  end loop;
end
$$;


-- 5. updated_at lo pone siempre el servidor ----------------------------------
-- En cada INSERT y UPDATE (también en el upsert de la app). En UPDATE avanza al
-- menos un microsegundo, así la marca cambia siempre aunque el reloj se repita.

create or replace function public.user_data_set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and old.updated_at is not null then
    new.updated_at := greatest(pg_catalog.now(), old.updated_at + interval '1 microsecond');
  else
    new.updated_at := pg_catalog.now();
  end if;
  return new;
end;
$$;

comment on function public.user_data_set_updated_at() is
  'Life OS: fija updated_at en cada escritura de public.user_data (el cliente no lo envía).';

drop trigger if exists user_data_set_updated_at on public.user_data;
create trigger user_data_set_updated_at
  before insert or update on public.user_data
  for each row execute function public.user_data_set_updated_at();

-- Avisa (sin tocarlos) de otros triggers que pudieran pisar updated_at.
do $$
declare
  tg record;
begin
  for tg in
    select t.tgname from pg_catalog.pg_trigger t
     where t.tgrelid = 'public.user_data'::regclass
       and not t.tgisinternal and t.tgname <> 'user_data_set_updated_at'
  loop
    raise notice 'Aviso: public.user_data tiene otro trigger: %. Revísalo en el panel.', tg.tgname;
  end loop;
end
$$;


-- 6. Seguridad: RLS y permisos -----------------------------------------------

alter table public.user_data enable row level security;

-- Nadie sin sesión (anon) puede hacer nada. Con sesión, solo leer, crear y
-- actualizar: ni borrar ni vaciar la tabla.
revoke all on table public.user_data from public, anon, authenticated;
grant select, insert, update on table public.user_data to authenticated;
-- service_role (solo servidor, nunca en la app) mantiene acceso completo.
grant all on table public.user_data to service_role;

-- Si la tabla del panel tuviera una columna autonumérica (p. ej. id bigserial),
-- authenticated necesita usar su secuencia para poder insertar.
do $$
declare
  seq record;
begin
  for seq in
    select d.objid::regclass as name
      from pg_catalog.pg_depend d
      join pg_catalog.pg_class c on c.oid = d.objid and c.relkind = 'S'
     where d.refobjid = 'public.user_data'::regclass and d.deptype in ('a', 'i')
  loop
    execute pg_catalog.format('grant usage, select on sequence %s to authenticated', seq.name);
  end loop;
end
$$;

-- Quitamos TODAS las políticas que hubiera en esta tabla (las del panel podían
-- ser más permisivas: en Postgres las políticas se suman con OR) y dejamos solo
-- las tres de abajo.
do $$
declare
  p record;
begin
  for p in
    select pol.polname from pg_catalog.pg_policy pol
     where pol.polrelid = 'public.user_data'::regclass
  loop
    raise notice 'Se elimina la política existente: %', p.polname;
    execute pg_catalog.format('drop policy %I on public.user_data', p.polname);
  end loop;
end
$$;

-- (select auth.uid()) se calcula una vez por consulta, no una vez por fila.
create policy user_data_select_own on public.user_data
  for select to authenticated
  using ((select auth.uid()) = user_id);

create policy user_data_insert_own on public.user_data
  for insert to authenticated
  with check ((select auth.uid()) = user_id);

create policy user_data_update_own on public.user_data
  for update to authenticated
  using      ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);


-- 7. Documentación en el propio panel y recarga de la API ---------------------

comment on table public.user_data is
  'Life OS: datos de la app de cada usuario (una fila JSON por usuario). Ver docs/SUPABASE.md.';
comment on column public.user_data.user_id    is 'Usuario de auth.users al que pertenece la fila.';
comment on column public.user_data.data       is 'Todos los datos sincronizados de la app (objeto JSON).';
comment on column public.user_data.device     is 'Nombre del dispositivo que hizo la última subida.';
comment on column public.user_data.updated_at is 'Hora de la última escritura; la fija el servidor (trigger).';

notify pgrst, 'reload schema';
