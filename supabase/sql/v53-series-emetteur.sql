-- =====================================================================
-- SÉRIE DE RÉFÉRENCES PROPRE À UNE SECONDE ENTITÉ ÉMETTRICE
-- ---------------------------------------------------------------------
-- Certains devis ponctuels sont émis par une autre structure que le
-- cabinet qui tient l'application. Ils portent alors leur propre série,
-- par exemple JLT-DEV-2026-0001, avec un compteur distinct.
--
-- Sans ce script, l'application reste utilisable : elle reprend un rang
-- du compteur partagé et le préfixe (JLT-DEV-2026-0137). Aucun doublon
-- n'est possible, mais la série de la seconde entité comporte des trous.
-- Ce script lui donne sa propre numérotation, repartant de 0001.
--
-- À exécuter UNE FOIS par projet Supabase, dans le SQL Editor.
-- Idempotent : le relancer ne perd aucun compteur.
--
-- Choix d'implémentation : une TABLE DISTINCTE, et non une colonne
-- ajoutée à `compteurs_references`. Ajouter la série à la clé primaire
-- de cette table casserait le `on conflict (annee)` de la fonction
-- `next_references` livrée par v49 — donc toute la numérotation
-- principale. Ici, v49 et v53 sont indépendants : rejouer l'un ne peut
-- pas abîmer l'autre, dans n'importe quel ordre.
--
-- Prérequis : aucun. v49-numerotation.sql reste nécessaire pour la série
-- principale, mais les deux scripts ne se touchent pas.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Le compteur des séries secondaires
-- ---------------------------------------------------------------------
create table if not exists public.compteurs_references_series (
  serie       text    not null,
  annee       integer not null,
  valeur      integer not null default 0,
  updated_at  timestamptz not null default now(),
  primary key (serie, annee)
);

comment on table public.compteurs_references_series is
  'Dernier rang attribué par série secondaire et par année. La série principale (DEV) reste dans compteurs_references, servie par next_references.';

alter table public.compteurs_references_series enable row level security;

-- Personne n'écrit dans cette table directement : tout passe par la
-- fonction ci-dessous, qui s'exécute avec les droits de son propriétaire.
drop policy if exists compteurs_series_lecture on public.compteurs_references_series;
create policy compteurs_series_lecture on public.compteurs_references_series
  for select to authenticated using (true);

grant select on public.compteurs_references_series to authenticated;
grant select, insert, update on public.compteurs_references_series to service_role;


-- ---------------------------------------------------------------------
-- 2. Reprise de l'existant
-- ---------------------------------------------------------------------
-- Des devis peuvent déjà porter une référence préfixée : ceux émis avant
-- l'exécution de ce script, numérotés sur le compteur partagé puis
-- préfixés par l'application. La série démarre après le plus haut rang
-- constaté, sinon elle repartirait à 0001 et produirait des doublons.
insert into public.compteurs_references_series (serie, annee, valeur)
select serie, annee, max(rang)
  from (
    select substring(reference from '^([A-Z0-9]+)-DEV-')               as serie,
           substring(reference from '^[A-Z0-9]+-DEV-(\d{4})-')::int    as annee,
           substring(reference from '^[A-Z0-9]+-DEV-\d{4}-(\d+)')::int as rang
      from public.devis
     where reference ~ '^[A-Z0-9]+-DEV-\d{4}-\d+$'
  ) t
 where serie is not null and annee is not null
 group by serie, annee
    on conflict (serie, annee) do update
   set valeur = greatest(public.compteurs_references_series.valeur, excluded.valeur),
       updated_at = now();


-- ---------------------------------------------------------------------
-- 3. La fonction appelée par l'application
-- ---------------------------------------------------------------------
-- Même mécanique que `next_references` : `update ... returning` pose un
-- verrou de ligne, donc deux collaborateurs qui valident au même instant
-- obtiennent deux rangs distincts, sans collision et sans trou.
create or replace function public.next_references_serie(p_year integer, p_serie text)
returns table (devis_ref text, lm_ref text)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_rang  integer;
  v_serie text;
begin
  if p_year is null or p_year < 2000 or p_year > 2999 then
    raise exception 'Année de numérotation invalide : %', p_year;
  end if;

  v_serie := upper(nullif(btrim(coalesce(p_serie, '')), ''));
  if v_serie is null or v_serie !~ '^[A-Z0-9]{1,12}$' then
    raise exception 'Série de numérotation invalide : %', p_serie;
  end if;
  if v_serie in ('DEV', 'LM') then
    raise exception 'La série principale se demande par next_references(p_year).';
  end if;

  insert into public.compteurs_references_series (serie, annee, valeur)
       values (v_serie, p_year, 0)
  on conflict (serie, annee) do nothing;

  update public.compteurs_references_series
     set valeur = valeur + 1, updated_at = now()
   where serie = v_serie and annee = p_year
  returning valeur into v_rang;

  return query
    select format('%s-DEV-%s-%s', v_serie, p_year, lpad(v_rang::text, 4, '0')),
           format('%s-LM-%s-%s',  v_serie, p_year, lpad(v_rang::text, 4, '0'));
end;
$$;

revoke all on function public.next_references_serie(integer, text) from public;
grant execute on function public.next_references_serie(integer, text) to authenticated;


-- ---------------------------------------------------------------------
-- 4. Contrôle
-- ---------------------------------------------------------------------
-- À exécuter séparément. Le premier appel consomme un rang : le numéro
-- obtenu sera simplement sauté.
--
-- select * from public.next_references_serie(extract(year from now())::int, 'JLT');
-- select * from public.compteurs_references_series order by serie, annee desc;
-- select * from public.compteurs_references order by annee desc;
