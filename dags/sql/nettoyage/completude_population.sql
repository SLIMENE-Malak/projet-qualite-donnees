-- Amélioration de la complétude : Population (S1 Paris ou S2 Evry).
-- Table traitée : {{ params.table }} ; codage de la CSP dans la source : {{ params.codage_csp }}
--   * libelle : la CSP est un libellé ("Cadre"), traduit par s3.correspondance_csp (Paris)
--   * code    : la CSP est déjà un id_csp ("3") (Evry)
--
-- Adresse : aucune source ne permet de retrouver une adresse manquante (aucune clé ne
-- relie une personne à un logement). Elle reste NULL, avec le statut 'inconnue' ; ces
-- personnes sont exclues des calculs par adresse (Consommation_CSP). Rien n'est inventé.
--
-- CSP : la colonne source est complète. Après traduction en id_csp, un libellé sans
-- catégorie dans s3.csp (Etudiant, Retraitée) donne id_csp NULL : statut 'non_classable'.
-- Aucune catégorie ne lui est attribuée.
ALTER TABLE {{ params.table }}
    ADD COLUMN IF NOT EXISTS statut_adresse TEXT,
    ADD COLUMN IF NOT EXISTS id_csp TEXT,
    ADD COLUMN IF NOT EXISTS statut_csp TEXT;

UPDATE {{ params.table }} p
SET statut_adresse = CASE
        WHEN NULLIF(TRIM(p.adresse), '') IS NULL THEN 'inconnue'
        ELSE 'renseignee'
    END,
    id_csp = (
        SELECT s.id_csp
        FROM s3.csp s
{% if params.codage_csp == 'libelle' %}
            JOIN s3.correspondance_csp m ON m.id_csp = s.id_csp
        WHERE m.libelle_source = TRIM(p.csp)
{% else %}
        WHERE s.id_csp = TRIM(p.csp)
{% endif %}
    );

UPDATE {{ params.table }} p
SET statut_csp = CASE
        WHEN NULLIF(TRIM(p.csp), '') IS NULL THEN 'inconnue'
        WHEN p.id_csp IS NOT NULL THEN 'classee'
        ELSE 'non_classable'
    END;
