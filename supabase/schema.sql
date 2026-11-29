-- Luis' Wunschzettel: Tabellen, Rechte und Funktionen für die Reservierungen.
-- Einmal komplett in den Supabase SQL-Editor einfügen und ausführen (Projekt > SQL Editor > New query).
-- Enthält keine Geheimnisse, kann im Repo liegen.

-- Sichtbare Reservierungen: wer etwas reserviert hat, ohne Namen, nur "vergeben".
create table if not exists reservations (
  wish_id text primary key,
  option_index int not null,
  reserved_at timestamptz not null default now()
);

-- Die Rückgängig-Tokens liegen in einer eigenen Tabelle ohne jeden Lesezugriff,
-- damit sie nie über die normale Abfrage oder Realtime nach außen gelangen.
create table if not exists reservation_tokens (
  wish_id text primary key references reservations(wish_id) on delete cascade,
  token text not null
);

alter table reservations enable row level security;
alter table reservation_tokens enable row level security;

-- Jeder darf den Reservierungsstatus lesen (für die Live-Anzeige "Reserviert").
drop policy if exists "anon kann reservations lesen" on reservations;
create policy "anon kann reservations lesen" on reservations
  for select to anon using (true);

-- Schreiben (Einfügen, Löschen) läuft ausschließlich über die Funktionen unten,
-- deshalb bekommt die anon-Rolle direkt keine Insert/Update/Delete-Rechte.
revoke insert, update, delete on reservations from anon;
revoke all on reservation_tokens from anon, authenticated;

grant select on reservations to anon;

-- Reservieren: legt die Zeile + das Token an. Gibt false zurück, wenn der Wunsch
-- gerade eben von jemand anderem geschnappt wurde (Primary-Key-Konflikt), statt
-- einen Fehler zu werfen – dafür zeigt die Seite dann die freundliche Meldung.
create or replace function reserve_wish(p_wish_id text, p_option_index int, p_token text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into reservations (wish_id, option_index) values (p_wish_id, p_option_index);
  insert into reservation_tokens (wish_id, token) values (p_wish_id, p_token);
  return true;
exception
  when unique_violation then
    return false;
end;
$$;

-- Rückgängig: löscht nur, wenn das übergebene Token zum gespeicherten passt.
create or replace function unreserve_wish(p_wish_id text, p_token text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  ok boolean;
begin
  select exists(
    select 1 from reservation_tokens where wish_id = p_wish_id and token = p_token
  ) into ok;
  if ok then
    delete from reservations where wish_id = p_wish_id;
  end if;
  return ok;
end;
$$;

grant execute on function reserve_wish(text, int, text) to anon;
grant execute on function unreserve_wish(text, text) to anon;

-- Realtime: Änderungen an reservations live an alle offenen Seiten schicken.
-- (reservation_tokens bleibt bewusst außen vor, damit kein Token je gesendet wird.)
alter publication supabase_realtime add table reservations;

-- Ohne REPLICA IDENTITY FULL schickt Postgres bei DELETE keine Zeilendaten mit,
-- dann wüsste kein anderes offenes Fenster, welcher wish_id wieder frei wurde.
alter table reservations replica identity full;
