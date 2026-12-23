-- Buat dulu user admin@bloom.store di Authentication, baru jalankan file ini.
create table admins(uid uuid primary key);
insert into admins select id from auth.users where email='admin@bloom.store';
create function is_admin() returns boolean language sql security definer set search_path=public as
$$select exists(select 1 from admins where uid=auth.uid())$$;

create table content(id uuid primary key default gen_random_uuid(), type text not null, data jsonb not null, created_at timestamptz default now());
create table orders(id uuid primary key default gen_random_uuid(),
 code text unique default 'BL-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,12)),
 product text, price bigint, name text, wa text,
 status text default 'baru' check(status in('baru','diterima','selesai')),
 paid boolean default false, created_at timestamptz default now(),
 check(status<>'selesai' or paid));
create table secrets(order_id uuid primary key references orders on delete cascade, email text, pass text, bind text, note text);

alter table admins enable row level security;
alter table content enable row level security;
alter table orders enable row level security;
alter table secrets enable row level security;
create policy r on content for select using(true);
create policy w on content for all using(is_admin()) with check(is_admin());
create policy a on orders for all using(is_admin()) with check(is_admin());
create policy a on secrets for all using(is_admin()) with check(is_admin());

create function create_order(pid uuid, n text, w text) returns text language plpgsql security definer set search_path=public as $$
declare p jsonb; c text; begin
 select data into p from content where id=pid and type='product';
 if p is null or length(trim(n))<2 or w !~ '^[0-9]{9,15}$' then raise exception 'Data tidak valid'; end if;
 insert into orders(product,price,name,wa) values(p->>'title',(p->>'promo')::bigint,left(n,60),w) returning code into c;
 return c; end$$;

create function check_order(c text, w text) returns json language sql security definer set search_path=public as $$
 select json_build_object('product',o.product,'price',o.price,'status',o.status,'paid',o.paid,
  'akun',case when o.status='selesai' and o.paid then to_json(s) end)
 from orders o left join secrets s on s.order_id=o.id where o.code=upper(trim(c)) and o.wa=w$$;

insert into storage.buckets(id,name,public) values('media','media',true);
create policy up on storage.objects for insert with check(bucket_id='media' and is_admin());
create policy sel on storage.objects for select using(bucket_id='media' and is_admin());
create policy del on storage.objects for delete using(bucket_id='media' and is_admin());
