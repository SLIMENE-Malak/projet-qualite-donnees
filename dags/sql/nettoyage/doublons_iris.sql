-- Doublons de clé dans IRIS (nettoyage.s4_iris) : (id_rue, id_ville) doit identifier une ligne.
--   * Doublon exact (même rue, même ville, même IRIS) : une seule ligne est gardée.
--   * Même clé, IRIS différents (BROCA, Paris -> Croulebarbe 7 et Val de Grace 1) :
--     rien dans les sources ne permet de choisir. Les deux lignes sont gardées avec le
--     statut 'cle_ambigue' : une rue rattachée à deux IRIS compte dans les deux, comme
--     dans le calcul des cibles. Aucun IRIS n'est attribué par connaissance extérieure.
ALTER TABLE nettoyage.s4_iris
    ADD COLUMN IF NOT EXISTS statut_cle TEXT;

-- 1. Doublons exacts : suppression des lignes en trop
DELETE FROM nettoyage.s4_iris a
USING nettoyage.s4_iris b
WHERE a.ctid > b.ctid
    AND LOWER(TRIM(a.id_rue)) = LOWER(TRIM(b.id_rue))
    AND a.id_ville = b.id_ville
    AND LOWER(TRIM(a.id_iris)) = LOWER(TRIM(b.id_iris));

-- 2. Statut de la clé
UPDATE nettoyage.s4_iris i
SET statut_cle = CASE WHEN c.nb_lignes > 1 THEN 'cle_ambigue' ELSE 'unique' END
FROM (
    SELECT LOWER(TRIM(id_rue)) AS rue, id_ville, COUNT(*) AS nb_lignes
    FROM nettoyage.s4_iris
    GROUP BY LOWER(TRIM(id_rue)), id_ville
) c
WHERE LOWER(TRIM(i.id_rue)) = c.rue
    AND i.id_ville = c.id_ville;
