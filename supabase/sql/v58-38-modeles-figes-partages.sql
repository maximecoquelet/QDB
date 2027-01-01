-- =====================================================================
-- SERRE v58.38 — DÉMARRAGE ALLÉGÉ, 2e ÉTAPE (MODÈLES FIGÉS PARTAGÉS)
-- ---------------------------------------------------------------------
-- À exécuter dans Supabase → SQL Editor, APRÈS v58-demarrage-allege.sql.
-- Idempotent. Remplace la vue devis_resume et ajoute la vue devis_figes.
-- Ne modifie aucune donnée ni aucune table.
--
-- Pourquoi : chaque dossier signé embarque une copie du modèle de tarifs
-- (`frozenModel`, ~30 Ko) et de la trame de lettre (`frozenLetter`,
-- ~16 Ko) en vigueur à la signature. Ces copies sont le plus souvent
-- identiques d'un dossier à l'autre. La vue devis_resume les remplace par
-- leur empreinte ({"__fige": "<md5>"}), et devis_figes renvoie chaque
-- copie distincte UNE fois. L'application remet chaque copie à sa place
-- avant tout calcul : les montants sont calculés exactement comme avant.
--
-- `security_invoker = true` : les deux vues appliquent les droits (RLS)
-- de l'utilisateur connecté, exactement comme une lecture de `devis`.
-- Source : https://www.postgresql.org/docs/current/sql-createview.html
-- =====================================================================

create or replace view public.devis_resume
with (security_invoker = true) as
select
  d.id,
  d.created_at,
  d.rev,
  (d.data - 'frozenDocs' - 'versions' - 'frozenModel' - 'frozenLetter')
  -- documents archivés : repère (v58.37)
  || case when jsonb_typeof(d.data->'frozenDocs') = 'object' then
       jsonb_build_object('frozenDocs', (
         select coalesce(jsonb_object_agg(k,
                  case when jsonb_typeof(v) = 'string' and v #>> '{}' <> ''
                       then to_jsonb('__SERRE_ALLEGE__'::text) else v end), '{}'::jsonb)
         from jsonb_each(d.data->'frozenDocs') as f(k, v)))
     else '{}'::jsonb end
  -- versions archivées : fiche sans copies (v58.37)
  || case when jsonb_typeof(d.data->'versions') = 'array' then
       jsonb_build_object('versions', (
         select coalesce(jsonb_agg(
                  case when jsonb_typeof(v) = 'object' and (v ? 'docs' or v ? 'model' or v ? 'letter')
                       then (v - 'docs' - 'model' - 'letter') || '{"allege": true}'::jsonb
                       else v end
                  order by o), '[]'::jsonb)
         from jsonb_array_elements(d.data->'versions') with ordinality as t(v, o)))
     else '{}'::jsonb end
  -- modèle et trame figés : empreinte (v58.38) ; toute autre valeur inchangée
  || case when jsonb_typeof(d.data->'frozenModel') = 'object'
          then jsonb_build_object('frozenModel', jsonb_build_object('__fige', md5((d.data->'frozenModel')::text)))
          when d.data ? 'frozenModel' then jsonb_build_object('frozenModel', d.data->'frozenModel')
          else '{}'::jsonb end
  || case when jsonb_typeof(d.data->'frozenLetter') = 'object'
          then jsonb_build_object('frozenLetter', jsonb_build_object('__fige', md5((d.data->'frozenLetter')::text)))
          when d.data ? 'frozenLetter' then jsonb_build_object('frozenLetter', d.data->'frozenLetter')
          else '{}'::jsonb end
  as data,
  coalesce(jsonb_typeof(d.data->'frozenDocs') = 'object', false)
  or exists (select 1
             from jsonb_array_elements(case when jsonb_typeof(d.data->'versions') = 'array'
                                            then d.data->'versions' else '[]'::jsonb end) v
             where jsonb_typeof(v) = 'object' and (v ? 'docs' or v ? 'model' or v ? 'letter'))
  as allege
from public.devis d;

comment on view public.devis_resume is
  'Dossiers sans les copies des documents archivés (v58.37) ; modèle et trame figés remplacés par leur empreinte, contenu dans devis_figes (v58.38). Droits de l''utilisateur (security_invoker).';

create or replace view public.devis_figes
with (security_invoker = true) as
select distinct on (empreinte) empreinte, contenu
from (
  select md5((d.data->'frozenModel')::text) as empreinte, d.data->'frozenModel' as contenu
  from public.devis d where jsonb_typeof(d.data->'frozenModel') = 'object'
  union all
  select md5((d.data->'frozenLetter')::text), d.data->'frozenLetter'
  from public.devis d where jsonb_typeof(d.data->'frozenLetter') = 'object'
) x;

comment on view public.devis_figes is
  'Modèles et trames figés distincts des dossiers signés, par empreinte md5 (v58.38). Droits de l''utilisateur (security_invoker).';

revoke all on public.devis_resume from anon;
revoke all on public.devis_figes  from anon;
grant select on public.devis_resume to authenticated;
grant select on public.devis_figes  to authenticated;

-- ---------------------------------------------------------------------
-- Contrôle (facultatif) : volume lu au démarrage, avant / après.
-- ---------------------------------------------------------------------
-- select count(*) as dossiers,
--        pg_size_pretty(sum(length(data::text))::bigint) as table_complete,
--        (select pg_size_pretty(sum(length(data::text))::bigint) from public.devis_resume) as vue_resume,
--        (select pg_size_pretty(sum(length(contenu::text))::bigint) from public.devis_figes) as figes_partages,
--        (select count(*) from public.devis_figes) as copies_distinctes
-- from public.devis;
