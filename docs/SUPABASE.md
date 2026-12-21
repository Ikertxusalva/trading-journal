# Tus datos en Supabase: qué hay y cómo comprobarlo

Esta guía explica dónde guarda Life OS tus datos en la nube, qué reglas los protegen y cómo comprobar, sin cambiar nada, que tu proyecto de Supabase está como debe. No hace falta saber programar: solo copiar y pegar.

- Proyecto de Supabase: `jrqdfqmtfxqbfiiaxwaa`
- Tabla: `public.user_data`
- Definición completa: [`supabase/migrations/20261221000000_user_data.sql`](../supabase/migrations/20261221000000_user_data.sql)

> **Importante.** Hasta ahora la tabla y sus reglas solo existían en tu panel de Supabase, no en el código. La migración de este repositorio describe cómo **deberían** ser. Antes de aplicarla, compara tu panel con lo que dice esta guía (sección 3).

---

## 1. Qué guarda la tabla

Una fila por persona. Cada fila tiene cuatro columnas:

| Columna | Qué es | Ejemplo |
|---|---|---|
| `user_id` | Quién es el dueño de la fila. Es el identificador de su cuenta en Supabase. | `3f2a…-…` |
| `data` | Todos sus datos de Life OS en un único documento JSON: calendario, recordatorios, hábitos, rutinas, retos, entrenos… | `{"habits": […], …}` |
| `device` | El nombre del último dispositivo que subió datos. | `iPhone de Iker` |
| `updated_at` | Cuándo se escribió la fila por última vez. La pone el servidor, no la app. | `2026-12-21 16:40:00+00` |

Lo propio de cada iPhone (datos de Salud y Tiempo de uso) **no se sube**.

La app solo hace tres cosas con esta tabla:

1. **Preguntar la hora de la última versión** (`updated_at`) para saber si hay algo nuevo.
2. **Bajar los datos** (`data` y `updated_at`).
3. **Subir los datos**: crea la fila si no existe o la sustituye si ya existe.

**Nunca borra filas.**

## 2. Las reglas y por qué existe cada una

| Regla | Para qué sirve |
|---|---|
| **`user_id` es único** (clave primaria) | Garantiza una sola fila por persona. Además, la app lo necesita para «crear o sustituir» en un solo paso. |
| **`user_id` apunta a la cuenta, con borrado en cascada** | Si se borra una cuenta en Supabase, se borran también sus datos. No quedan datos huérfanos de gente que ya no está. |
| **`data` tiene que ser un objeto JSON y no puede estar vacío** | Evita que una subida rota deje la fila sin datos o con algo que la app no sabría leer. |
| **`data` no puede pasar de 10 MB** | Es muchísimo más de lo que ocupa un uso normal. Sirve para frenar abusos o errores que llenen la base de datos. |
| **`device` no puede pasar de 200 caracteres** | Lo mismo: un nombre de dispositivo nunca es tan largo. |
| **`updated_at` lo pone el servidor en cada escritura** (trigger `user_data_set_updated_at`) | La app decide si bajar o subir comparando esta hora, así que tiene que cambiar **siempre** que se escribe. La app no la envía; aunque alguien la enviara, el servidor la ignora y pone la suya. |
| **RLS activado** (Row Level Security, «seguridad por filas») | Sin RLS, cualquiera con la clave pública de la app podría leer los datos de todo el mundo. Con RLS, cada consulta solo ve las filas que permiten las políticas de abajo. |
| **`anon` no tiene ningún permiso** | `anon` es «alguien sin sesión iniciada». No tiene nada que hacer con tus datos. |
| **`authenticated` solo puede leer, crear y actualizar** | `authenticated` es «alguien con sesión». No puede borrar ni vaciar la tabla, porque la app nunca lo necesita. |
| **Tres políticas: leer, crear y actualizar solo lo tuyo** (`auth.uid() = user_id`) | Cada persona solo puede ver, crear o cambiar **su propia** fila. Tampoco puede pasarle su fila a otra persona. |

Notas para quien sepa algo de Postgres:

- Las políticas usan `(select auth.uid())` en vez de `auth.uid()`. Así se calcula una vez por consulta y no una vez por fila; es la recomendación de Supabase.
- La migración **borra cualquier otra política** que haya en esta tabla antes de crear las tres suyas. En Postgres las políticas se suman: si en el panel hubiera una del tipo «todos pueden leer», seguiría abriendo la puerta aunque añadiéramos las nuestras.
- `service_role` (la clave secreta, que nunca va en la app) conserva acceso completo y no está sujeta a RLS.

## 3. Comparar tu panel con esta guía (solo lectura)

Estas consultas **solo leen**: no cambian nada. Ve a tu proyecto de Supabase → **SQL Editor** → **New query**, pega cada una y pulsa **Run**.

**Guarda el resultado de todas (copia el texto o haz una captura) antes de aplicar la migración.** Si algo saliera mal, te servirá para volver a dejarlo como estaba.

### 3.1. ¿Existe la tabla y qué columnas tiene?

```sql
select column_name, data_type, is_nullable, column_default
from information_schema.columns
where table_schema = 'public' and table_name = 'user_data'
order by ordinal_position;
```

**Lo esperado:** cuatro filas.

| column_name | data_type | is_nullable |
|---|---|---|
| user_id | uuid | NO |
| data | jsonb | NO |
| device | text | YES |
| updated_at | timestamp with time zone | NO |

Si la tabla se creó a mano en el panel, puede que `data` o `updated_at` salgan con `YES`. No pasa nada: la migración no lo cambia, para no tocar filas antiguas, pero la regla `user_data_data_is_object` impide guardar datos vacíos y el trigger pone siempre la hora.

Si `user_id` no es `uuid` o `data` no es `jsonb`, la migración se detendrá sin cambiar nada y te dirá por qué. Si hay **columnas de más**, no pasa nada, salvo que sean obligatorias y no tengan valor por defecto: en ese caso la migración te avisará, porque la app no las rellena.

### 3.2. ¿Está activado RLS?

```sql
select relname as tabla,
       relrowsecurity as rls_activado,
       relforcerowsecurity as rls_forzado
from pg_class
where oid = 'public.user_data'::regclass;
```

**Lo esperado:** `rls_activado = true`. Si sale `false`, **es urgente**: tus datos se pueden leer con la clave pública. `rls_forzado` puede ser `false`; solo afecta al dueño de la tabla, no a la app.

### 3.3. ¿Qué políticas hay?

```sql
select policyname, cmd, roles, qual as usando, with_check as comprobando
from pg_policies
where schemaname = 'public' and tablename = 'user_data'
order by policyname;
```

**Lo esperado:** exactamente estas tres.

| policyname | cmd | roles | usando | comprobando |
|---|---|---|---|---|
| user_data_insert_own | INSERT | {authenticated} | *(vacío)* | `(( SELECT auth.uid() AS uid) = user_id)` |
| user_data_select_own | SELECT | {authenticated} | `(( SELECT auth.uid() AS uid) = user_id)` | *(vacío)* |
| user_data_update_own | UPDATE | {authenticated} | `(( SELECT auth.uid() AS uid) = user_id)` | `(( SELECT auth.uid() AS uid) = user_id)` |

**Señales de alarma:**

- Cualquier política con `usando` = `true`, o sin `user_id` en la condición: deja ver datos ajenos.
- Políticas con `roles` = `{public}` o `{anon}`.
- Políticas de `DELETE` o `ALL`: no son peligrosas si la condición es `auth.uid() = user_id`, pero la app no las necesita.

Si en tu panel tienen **otros nombres** pero hacen lo mismo, no hay problema: la migración las sustituye por estas.

### 3.4. ¿Qué permisos tiene cada rol?

```sql
select grantee as rol,
       string_agg(privilege_type, ', ' order by privilege_type) as permisos
from information_schema.role_table_grants
where table_schema = 'public' and table_name = 'user_data'
group by grantee
order by grantee;
```

**Lo esperado:**

| rol | permisos |
|---|---|
| authenticated | INSERT, SELECT, UPDATE |
| postgres | *(todos)* |
| service_role | *(todos)* |

**`anon` no debe aparecer.** Antes de la migración es normal que `anon` y `authenticated` tengan todos los permisos, porque Supabase los da por defecto. Con RLS activado y unas buenas políticas eso no deja ver nada, pero quitarlos añade una segunda barrera.

### 3.5. ¿Hay trigger para `updated_at`?

```sql
select tgname as trigger,
       tgenabled as estado,
       pg_get_triggerdef(oid) as definicion
from pg_trigger
where tgrelid = 'public.user_data'::regclass and not tgisinternal;
```

**Lo esperado:** una fila, `user_data_set_updated_at`, con estado `O` (activado).

Si **no hay ninguno**, `updated_at` puede no cambiar al subir datos, y otros dispositivos no se enterarían de los cambios. Si hay **otro** (por ejemplo `handle_updated_at` u `on_update`), la migración no lo borra, solo avisa. Probablemente haga lo mismo y sea inofensivo, pero apúntalo.

### 3.6. Reglas de la tabla y tamaño de los datos

```sql
select conname as regla, convalidated as comprobada_en_filas_antiguas,
       pg_get_constraintdef(oid) as definicion
from pg_constraint
where conrelid = 'public.user_data'::regclass
order by conname;
```

**Lo esperado:** `user_data_pkey`, `user_data_user_id_fkey` (con `ON DELETE CASCADE`), `user_data_data_is_object`, `user_data_data_size` y `user_data_device_length`.

Y para saber cuánto ocupan hoy los datos (no muestra su contenido):

```sql
select count(*) as filas,
       pg_size_pretty(max(octet_length(data::text))::bigint) as la_mas_grande,
       count(*) filter (where data is null or jsonb_typeof(data) <> 'object') as filas_raras
from public.user_data;
```

Si `la_mas_grande` se acerca a 10 MB, avisa antes de aplicar la migración, porque habría que subir el límite. `filas_raras` debería ser 0.

## 4. Prueba desde fuera: ¿se ven datos sin iniciar sesión?

Esta prueba hace lo mismo que haría un desconocido que hubiera sacado la clave pública de la app. Es **solo lectura**. En el Mac, abre **Terminal**, pega esto y pulsa Intro:

```bash
curl -s "https://jrqdfqmtfxqbfiiaxwaa.supabase.co/rest/v1/user_data?select=user_id,updated_at&limit=5" \
  -H "apikey: sb_publishable_7z_2M3d5F2OqhqNzmVHoGQ_EWQhURzy"; echo
```

La clave que aparece es la **publicable**: ya va dentro de la app y es pública por diseño. **Nunca** pongas aquí la clave secreta (`service_role` o `sb_secret_…`), porque se salta todas las reglas y la prueba no serviría.

**Cómo leer el resultado:**

| Ves | Significa |
|---|---|
| `{"code":"42501", … "permission denied for table user_data" …}` | Correcto. Es lo que debe salir **después** de aplicar la migración. |
| `[]` | Correcto. Es lo normal **antes** de la migración, si RLS ya estaba activado. |
| Una lista con `user_id` y fechas | **Urgente.** Cualquiera puede ver qué cuentas hay, y probablemente también sus datos. Aplica la migración cuanto antes (sección 5) y repite la prueba. |
| `{"message":"Invalid API key" …}` o similar | La clave no es la de este proyecto. Revisa que la copiaste entera. |

## 5. Aplicar la migración

> **Antes de nada:**
> 1. **Revisa el archivo** [`supabase/migrations/20261221000000_user_data.sql`](../supabase/migrations/20261221000000_user_data.sql) o pide a alguien de confianza que lo revise.
> 2. **Guarda los resultados de la sección 3.** Son tu copia de cómo estaba todo.
> 3. Elige un momento en que no estés usando la app en dos dispositivos a la vez.

Qué hace y qué no hace:

- **No borra ni cambia ninguna fila de datos.** Si la tabla ya existe, se queda con sus filas.
- Crea la tabla si no existe y añade las columnas `device` o `updated_at` si faltan.
- Pone las reglas de la sección 2. Si alguna fila antigua no cumple una regla, no falla: la regla se aplica solo a lo que se escriba a partir de ahora, y te avisa.
- **Sustituye todas las políticas de esta tabla** por las tres de la sección 3.3.
- Si la tabla tiene algo incompatible (por ejemplo, `user_id` no es `uuid`), se detiene con un mensaje y no cambia nada.
- Se puede ejecutar más de una vez sin problema.

Pasos:

1. Supabase → tu proyecto → **SQL Editor** → **New query**.
2. Abre el archivo de la migración en GitHub, pulsa **Raw**, selecciona todo y cópialo.
3. Pégalo en el editor y pulsa **Run**. Supabase puede avisarte de que la consulta contiene operaciones «destructivas». Se refiere a que quita y vuelve a crear las políticas y el trigger; los datos no se tocan. Confirma.
4. Debe terminar con **Success**. Si sale un error en rojo, no se ha aplicado nada: copia el mensaje y pásalo al equipo.
5. Repite las consultas de la sección 3 y la prueba de la sección 4. Ahora deben coincidir con lo esperado.
6. Abre Life OS en el iPhone y comprueba que sincroniza: haz un cambio, espera unos segundos y mira que aparece en otro dispositivo, o cierra y vuelve a abrir la app.

### Si algo va mal después

- **La app no sincroniza** («El servidor respondió 403» o «401»): vuelve a ejecutar la consulta 3.3. Si faltan políticas, ejecuta otra vez la migración.
- **Quieres volver a las reglas anteriores:** con los resultados que guardaste en la sección 3, el equipo puede recrear las políticas antiguas. No hay que borrar la tabla ni los datos.
- **Una regla de tamaño molesta:** se puede quitar sola, sin tocar nada más, con `alter table public.user_data drop constraint user_data_data_size;`.
