-- =====================================================================
-- SERRE v58.37 — DÉMARRAGE ALLÉGÉ (VUE « RÉSUMÉ » DES DOSSIERS)
-- ---------------------------------------------------------------------
-- À exécuter dans Supabase → SQL Editor, APRÈS v50. Idempotent.
-- Ajoute une vue en lecture ; ne modifie aucune donnée ni aucune table.
--
-- Pourquoi : au démarrage, l'application lisait chaque dossier en entier,
-- y compris les copies HTML des documents transmis et signés
-- (`frozenDocs`, et `docs`/`model`/`letter` de chaque version archivée).
-- Un dossier signé pèse ainsi ~240 Ko, contre quelques Ko utiles au
-- portefeuille : c'est ce qui rendait l'ouverture lente sur téléphone.
--
-- La vue renvoie les mêmes dossiers, sans ces copies. L'application les
-- relit dans la table `devis` à l'ouverture d'un dossier, et TOUJOURS
-- avant d'enregistrer un dossier allégé : aucune copie ne peut être
-- perdue. Tant que la vue n'existe pas, l'application lit la table en
-- entier comme avant.
--
-- `security_invoker = true` : la vue applique les droits (RLS) de
-- l'utilisateur connecté, exactement comme une lecture de `devis`.
-- Source : https://www.postgresql.org/docs/current/sql-createview.html
--          https://supabase.com/docs/guides/database/postgres/row-level-security#views
-- =====================================================================

create or replace view public.devis_resume
with (security_invoker = true) as
select
  d.id,
  d.created_at,
  d.rev,
  -- `frozenDocs` : chaque document non vide est remplacé par un repère ;
  -- un document vide reste vide (la présence d'une lettre de mission se
  -- lit sur ce champ).
  -- `versions` : chaque version garde sa fiche (numéro, date, auteur,
  -- références, motif) mais perd ses copies, et porte `allege: true`.
  (d.data - 'frozenDocs' - 'versions')
  || case when jsonb_typeof(d.data->'frozenDocs') = 'object' then
       jsonb_build_object('frozenDocs', (
         select coalesce(jsonb_object_agg(k,
                  case when jsonb_typeof(v) = 'string' and v #>> '{}' <> ''
                       then to_jsonb('__SERRE_ALLEGE__'::text) else v end), '{}'::jsonb)
         from jsonb_each(d.data->'frozenDocs') as f(k, v)))
     else '{}'::jsonb end
  || case when jsonb_typeof(d.data->'versions') = 'array' then
       jsonb_build_object('versions', (
         select coalesce(jsonb_agg(
                  case when jsonb_typeof(v) = 'object' and (v ? 'docs' or v ? 'model' or v ? 'letter')
                       then (v - 'docs' - 'model' - 'letter') || '{"allege": true}'::jsonb
                       else v end
                  order by o), '[]'::jsonb)
         from jsonb_array_elements(d.data->'versions') with ordinality as t(v, o)))
     else '{}'::jsonb end
  as data,
  -- vrai si la vue a retiré quelque chose : l'application ne relit que ceux-là.
  coalesce(jsonb_typeof(d.data->'frozenDocs') = 'object', false)
  or exists (select 1
              from jsonb_array_elements(case when jsonb_typeof(d.data->'versions') = 'array'
                                             then d.data->'versions' else '[]'::jsonb end) v
              where jsonb_typeof(v) = 'object' and (v ? 'docs' or v ? 'model' or v ? 'letter'))
  as allege
from public.devis d;

comment on view public.devis_resume is
  'Dossiers sans les copies HTML des documents transmis/signés (v58.37). Lecture seule, droits de l''utilisateur (security_invoker).';

revoke all on public.devis_resume from anon;
grant select on public.devis_resume to authenticated;

-- ---------------------------------------------------------------------
-- Contrôle (facultatif) : poids lu au démarrage, avant / après.
-- ---------------------------------------------------------------------
-- select count(*) as dossiers,
--        pg_size_pretty(sum(length(data::text))::bigint)                   as table_complete,
--        (select pg_size_pretty(sum(length(data::text))::bigint) from public.devis_resume) as vue_resume
-- from public.devis;
