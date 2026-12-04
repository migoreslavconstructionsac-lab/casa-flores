-- CASA FLORES / instalar una vez en SQL Editor de un proyecto Supabase NUEVO.
-- No contiene datos personales ni credenciales. Nunca utilice service_role en el navegador.
begin;
create table if not exists public.cf_members (
 user_id uuid primary key references auth.users(id) on delete cascade,
 role text not null check(role in ('admin','viewer'))
);
create table if not exists public.cf_state (
 id integer primary key check(id=1), version bigint not null default 0,
 data jsonb not null, updated_at timestamptz not null default now()
);
create table if not exists public.cf_files (
 id uuid primary key, kind text not null check(kind in ('photo','document','expense','income','guarantee','houseDoc')),
 ref text not null, stage text not null, notes text not null default '', name text not null,
 mime text not null, size integer not null check(size between 1 and 20971520), path text not null unique,
 uploaded_at timestamptz not null default clock_timestamp(), uploader text not null,
 uploader_id uuid not null references auth.users(id)
);
create table if not exists public.cf_audit (
 id bigint generated always as identity primary key, at timestamptz not null default clock_timestamp(),
 actor uuid not null, action text not null, version bigint not null
);
-- Actualización compatible con la versión inicial, sin borrar datos.
alter table public.cf_files drop constraint if exists cf_files_kind_check;
alter table public.cf_files add constraint cf_files_kind_check check(kind in ('photo','document','expense','income','guarantee','houseDoc'));
alter table public.cf_members enable row level security;
alter table public.cf_state enable row level security;
alter table public.cf_files enable row level security;
alter table public.cf_audit enable row level security;
revoke all on public.cf_members,public.cf_state,public.cf_files,public.cf_audit from anon,authenticated;
create or replace function public.cf_role() returns text language sql stable security definer set search_path='' as $$
 select role from public.cf_members where user_id=(select auth.uid());
$$;
revoke all on function public.cf_role() from public,anon;
grant execute on function public.cf_role() to authenticated;
-- Una única casa familiar y sus futuras unidades. Solo miembros autorizados.
create or replace function public.cf_load() returns jsonb language plpgsql security definer set search_path='' as $$
declare r text:=public.cf_role(); result jsonb;
begin
 if r is null then raise exception 'Cuenta sin autorización para CASA FLORES'; end if;
 select jsonb_build_object('role',r,'version',s.version,'data',s.data,'files',coalesce((select jsonb_agg(to_jsonb(f) order by f.uploaded_at desc) from public.cf_files f),'[]'::jsonb)) into result from public.cf_state s where s.id=1;
 return result;
end; $$;
revoke all on function public.cf_load() from public,anon;
grant execute on function public.cf_load() to authenticated;
-- Proyección de filas de un mes para detectar cambios directos en periodos cerrados.
create or replace function public.cf_month_rows(d jsonb,m text) returns jsonb language sql immutable set search_path='' as $$
 select jsonb_build_object(
 'payments',coalesce((select jsonb_agg(x order by x->>'id') from jsonb_array_elements(d->'payments') x where x->>'month'=m or left(x->>'date',7)=m),'[]'::jsonb),
 'expenses',coalesce((select jsonb_agg(x order by x->>'id') from jsonb_array_elements(d->'expenses') x where x->>'month'=m or left(x->>'date',7)=m),'[]'::jsonb),
 'income',coalesce((select jsonb_agg(x order by x->>'id') from jsonb_array_elements(d->'income') x where x->>'month'=m or left(x->>'date',7)=m),'[]'::jsonb),
 'guarantees',coalesce((select jsonb_agg(x order by x->>'id') from jsonb_array_elements(d->'guarantees') x where left(x->>'date',7)=m),'[]'::jsonb),
 'transfers',coalesce((select jsonb_agg(x order by x->>'id') from jsonb_array_elements(d->'transfers') x where left(x->>'date',7)=m),'[]'::jsonb),
 'charges',coalesce((select jsonb_agg(x order by x->>'id') from jsonb_array_elements(d->'charges') x where x->>'month'=m),'[]'::jsonb),
 'prices',coalesce((select jsonb_agg(x order by x->>'id') from jsonb_array_elements(d->'prices') x where x->>'month'<=m),'[]'::jsonb),
 'leases',coalesce((select jsonb_agg(jsonb_build_object('id',x->>'id','room',x->>'room','start',x->>'start','end',case when left(coalesce(x->>'end',''),7)<=m then x->>'end' else '' end,'rent',x->'rent','due',x->'due') order by x->>'id') from jsonb_array_elements(d->'leases') x where left(x->>'start',7)<=m and (coalesce(x->>'end','')='' or left(x->>'end',7)>=m)),'[]'::jsonb),
 'assets',coalesce((select jsonb_agg(x order by x->>'id') from jsonb_array_elements(d->'assets') x where left(x->>'date',7)<=m),'[]'::jsonb),
 'opening',d->'settings'->'opening','openingDebt',d->'settings'->'openingDebt','openingPayable',d->'settings'->'openingPayable','budget',d->'settings'->'budgets'->m);
$$;
revoke all on function public.cf_month_rows(jsonb,text) from public,anon,authenticated;
create or replace function public.cf_save(p_version bigint,p_data jsonb,p_action text) returns bigint language plpgsql security definer set search_path='' as $$
declare v bigint; old_data jsonb; c jsonb; k text; m text; x jsonb;
begin
 if public.cf_role() is distinct from 'admin' then raise exception 'Solo el administrador puede modificar los datos'; end if;
 select version,data into v,old_data from public.cf_state where id=1 for update;
 if v is distinct from p_version then raise exception 'Otro dispositivo modificó los datos. Actualiza la página antes de guardar de nuevo.'; end if;
 if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>15000000 then raise exception 'Datos inválidos o demasiado grandes'; end if;
 foreach k in array array['rooms','tenants','leases','prices','charges','payments','guarantees','expenses','houseDocs','income','transfers','assets','closed','audit'] loop
  if jsonb_typeof(p_data->k) is distinct from 'array' then raise exception 'Estructura inválida: %',k; end if;
 end loop;
 if jsonb_typeof(p_data->'settings') is distinct from 'object' then raise exception 'Configuración inválida'; end if;
 foreach k in array array['payments','expenses','houseDocs','income','transfers','guarantees','assets'] loop
  for x in select * from jsonb_array_elements(p_data->k) loop
   if coalesce(x->>'date','') !~ '^\d{4}-\d{2}-\d{2}$' or (x->>'date')::date not between date '2026-10-01' and date '2100-12-31' then raise exception 'Fecha fuera del rango permitido'; end if;
   if x ? 'month' and ((x->>'month') !~ '^\d{4}-(0[1-9]|1[0-2])$' or x->>'month' not between '2026-10' and '2100-12') then raise exception 'Periodo inválido'; end if;
  end loop;
 end loop;
 for c in select * from jsonb_array_elements(old_data->'closed') loop
  m:=c->>'month';
  if public.cf_month_rows(old_data,m) is distinct from public.cf_month_rows(p_data,m) then raise exception 'El mes % está cerrado. Reabra y guarde antes de modificarlo.',m; end if;
 end loop;
 update public.cf_state set data=p_data,version=v+1,updated_at=clock_timestamp() where id=1;
 insert into public.cf_audit(actor,action,version) values(auth.uid(),left(coalesce(p_action,'Cambio'),12000),v+1);
 return v+1;
end; $$;
revoke all on function public.cf_save(bigint,jsonb,text) from public,anon;
grant execute on function public.cf_save(bigint,jsonb,text) to authenticated;
-- Archivos privados y sin permisos públicos. La fecha de subida proviene del servidor.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
 values('casa-private','casa-private',false,20971520,array['application/pdf','image/jpeg','image/png','image/webp','image/heic','image/heif'])
 on conflict(id) do update set public=false,file_size_limit=20971520,allowed_mime_types=excluded.allowed_mime_types;
drop policy if exists cf_private_read on storage.objects;
create policy cf_private_read on storage.objects for select to authenticated using (bucket_id='casa-private' and public.cf_role() in ('admin','viewer'));
drop policy if exists cf_private_insert on storage.objects;
create policy cf_private_insert on storage.objects for insert to authenticated with check (bucket_id='casa-private' and public.cf_role()='admin' and (storage.foldername(name))[1]='casa');
create or replace function public.cf_register_file(p_id uuid,p_kind text,p_ref text,p_stage text,p_notes text,p_name text,p_mime text,p_size integer) returns jsonb language plpgsql security definer set search_path='' as $$
declare f public.cf_files; k text; d jsonb; filepath text:='casa/'||p_id::text;
begin
 if public.cf_role() is distinct from 'admin' then raise exception 'Solo el administrador puede subir archivos'; end if;
 k:=case p_kind when 'photo' then 'leases' when 'document' then 'leases' when 'expense' then 'expenses' when 'houseDoc' then 'houseDocs' when 'income' then 'income' when 'guarantee' then 'guarantees' else null end;
 select data into d from public.cf_state where id=1;
 if k is null or not exists(select 1 from jsonb_array_elements(d->k) x where x->>'id'=p_ref) then raise exception 'Referencia de archivo inválida'; end if;
 if p_kind='photo' and (p_stage not in ('Antes','Durante','Después') or p_mime not like 'image/%') then raise exception 'Etapa o formato de fotografía inválido'; end if;
 if not exists(select 1 from storage.objects where bucket_id='casa-private' and name=filepath) then raise exception 'El archivo no está almacenado'; end if;
 insert into public.cf_files(id,kind,ref,stage,notes,name,mime,size,path,uploader,uploader_id)
 values(p_id,p_kind,p_ref,left(p_stage,100),left(coalesce(p_notes,''),4000),left(p_name,255),p_mime,p_size,filepath,coalesce(auth.jwt()->>'email',auth.uid()::text),auth.uid()) returning * into f;
 return to_jsonb(f);
end; $$;
revoke all on function public.cf_register_file(uuid,text,text,text,text,text,text,integer) from public,anon;
grant execute on function public.cf_register_file(uuid,text,text,text,text,text,text,integer) to authenticated;

insert into public.cf_state(id,data) values(1,$cf${"tenants": [], "leases": [], "prices": [], "charges": [], "payments": [], "guarantees": [], "expenses": [], "houseDocs": [], "income": [], "transfers": [], "assets": [], "closed": [], "audit": [], "rooms": [{"id": "401", "code": "401", "alias": "Lely", "floor": 4, "property": "Casa - Lima", "status": "Disponible", "type": "Habitación", "price": 0, "services": "Incluye agua y luz"}, {"id": "402", "code": "402", "alias": "Sandy", "floor": 4, "property": "Casa - Lima", "status": "Disponible", "type": "Habitación", "price": 0, "services": "Incluye agua y luz"}, {"id": "403", "code": "403", "alias": "Luisa", "floor": 4, "property": "Casa - Lima", "status": "Disponible", "type": "Habitación", "price": 0, "services": "Incluye agua y luz"}, {"id": "404", "code": "404", "alias": "Riki", "floor": 4, "property": "Casa - Lima", "status": "Disponible", "type": "Habitación", "price": 0, "services": "Incluye agua y luz"}, {"id": "405", "code": "405", "alias": "Elmer", "floor": 4, "property": "Casa - Lima", "status": "Disponible", "type": "Habitación", "price": 0, "services": "Incluye agua y luz"}, {"id": "406", "code": "406", "alias": "Medio", "floor": 4, "property": "Casa - Lima", "status": "Disponible", "type": "Habitación", "price": 0, "services": "Incluye agua y luz"}, {"id": "407", "code": "407", "alias": "Bety", "floor": 4, "property": "Casa - Lima", "status": "Disponible", "type": "Habitación", "price": 0, "services": "Incluye agua y luz"}, {"id": "301", "code": "301", "alias": "Lely", "floor": 3, "property": "Casa - Lima", "status": "Disponible", "type": "Habitación", "price": 0, "services": "Incluye agua y luz"}, {"id": "302", "code": "302", "alias": "Sandy", "floor": 3, "property": "Casa - Lima", "status": "Disponible", "type": "Habitación", "price": 0, "services": "Incluye agua y luz"}, {"id": "303", "code": "303", "alias": "Luisa", "floor": 3, "property": "Casa - Lima", "status": "Disponible", "type": "Habitación", "price": 0, "services": "Incluye agua y luz"}, {"id": "304", "code": "304", "alias": "Depósito", "floor": 3, "property": "Casa - Lima", "status": "Disponible", "type": "Depósito", "price": 0, "services": "Incluye agua y luz"}, {"id": "305", "code": "305", "alias": "F escalera", "floor": 3, "property": "Casa - Lima", "status": "Disponible", "type": "Habitación", "price": 0, "services": "Incluye agua y luz"}, {"id": "203", "code": "203", "alias": "Luisa", "floor": 2, "property": "Casa - Lima", "status": "Disponible", "type": "Habitación", "price": 0, "services": "Incluye agua y luz"}, {"id": "205", "code": "205", "alias": "Escalera", "floor": 2, "property": "Casa - Lima", "status": "Disponible", "type": "Habitación", "price": 0, "services": "Incluye agua y luz"}, {"id": "101", "code": "101", "alias": "Cochera", "floor": 1, "property": "Casa - Lima", "status": "Disponible", "type": "Cochera", "price": 0, "services": "Incluye agua y luz"}], "settings": {"opening": 0, "openingDebt": 0, "openingPayable": 0, "owner": "", "ownerDni": "", "address": "", "rules": "Respetar el descanso de los demás ocupantes.\nMantener limpios los ambientes y áreas comunes.\nComunicar oportunamente cualquier desperfecto.", "contributors": ["Liliana", "Víctor", "Sandy", "Lely", "Miki", "Otros"], "notes": ""}}$cf$::jsonb) on conflict(id) do nothing;
update public.cf_state set data=jsonb_set(data,'{houseDocs}','[]'::jsonb),version=version+1 where not (data ? 'houseDocs');
commit;

-- Luego cree los usuarios en Authentication > Users y ejecute, reemplazando los UUID:
-- insert into public.cf_members(user_id,role) values ('UUID-ADMIN','admin'),('UUID-PAPA','viewer'),('UUID-MAMA','viewer');
