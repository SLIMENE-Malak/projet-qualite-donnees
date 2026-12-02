-- Bilan avant / après de tous les facteurs (dernières exécutions réussies).
SELECT facteur, objet, metrique, avant, apres, unite, evolution, memes_sources
FROM qualite.v_avant_apres
ORDER BY facteur, objet, metrique;
