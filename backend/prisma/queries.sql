-- =====================================================================
-- queries.sql — Consultas de verificación del modelo ATS
-- =====================================================================
-- Consultas representativas para validar el modelo y demostrar el uso de
-- los índices definidos. Nombres en snake_case (la BD usa @map/@@map).
-- Pensadas para ejecutarse tras seed.sql.
--
-- Uso:  docker exec -i <contenedor_db> psql -U <user> -d <db> < queries.sql
-- =====================================================================

-- 1) Pipeline de una posición: candidatos y estado de su candidatura.
--    Usa los índices application_position_id_idx y application_status_idx.
SELECT p.title                          AS posicion,
       c.first_name || ' ' || c.last_name AS candidato,
       a.status                         AS estado,
       a.application_date               AS fecha
FROM "application" a
JOIN "position"  p ON p.id = a.position_id
JOIN "candidate" c ON c.id = a.candidate_id
WHERE p.title = 'Senior Backend Engineer'
ORDER BY a.application_date;

-- 2) Ofertas abiertas y visibles con su nº de candidaturas (LEFT JOIN
--    para incluir las que aún no tienen candidatos).
--    Usa el índice compuesto position_status_is_visible_idx.
SELECT p.title,
       p.location,
       p.status,
       COUNT(a.id) AS num_candidaturas
FROM "position" p
LEFT JOIN "application" a ON a.position_id = p.id
WHERE p.status = 'OPEN' AND p.is_visible = true
GROUP BY p.id, p.title, p.location, p.status
ORDER BY num_candidaturas DESC;

-- 3) Detalle de entrevistas: candidato, paso, entrevistador, resultado y nota.
--    Join de 5 tablas, recorriendo varias FKs indexadas.
SELECT c.first_name || ' ' || c.last_name AS candidato,
       istep.name        AS paso,
       itype.name        AS tipo,
       e.name            AS entrevistador,
       i.result          AS resultado,
       i.score           AS puntuacion,
       i.interview_date  AS fecha
FROM "interview" i
JOIN "application"    a     ON a.id = i.application_id
JOIN "candidate"     c     ON c.id = a.candidate_id
JOIN "interview_step" istep ON istep.id = i.interview_step_id
JOIN "interview_type" itype ON itype.id = istep.interview_type_id
JOIN "employee"      e     ON e.id = i.employee_id
ORDER BY i.interview_date;

-- 4) Avance de cada candidatura: último paso (mayor order_index) alcanzado.
--    CTE + window function ROW_NUMBER() particionando por candidatura
--    (patrón correcto de "top-1 por grupo" en PostgreSQL).
WITH avance AS (
  SELECT a.id AS application_id,
         c.first_name || ' ' || c.last_name AS candidato,
         istep.name        AS paso,
         istep.order_index AS orden,
         i.result          AS resultado,
         ROW_NUMBER() OVER (
           PARTITION BY a.id
           ORDER BY istep.order_index DESC
         ) AS rn
  FROM "application" a
  JOIN "candidate"     c     ON c.id = a.candidate_id
  JOIN "interview"     i     ON i.application_id = a.id
  JOIN "interview_step" istep ON istep.id = i.interview_step_id
)
SELECT candidato, paso AS ultimo_paso, orden, resultado
FROM avance
WHERE rn = 1
ORDER BY candidato;

-- 5) Puntuación media por posición (sólo entrevistas ya puntuadas).
SELECT p.title,
       ROUND(AVG(i.score), 1) AS score_medio,
       COUNT(i.id)            AS num_entrevistas
FROM "interview" i
JOIN "application" a ON a.id = i.application_id
JOIN "position"    p ON p.id = a.position_id
WHERE i.score IS NOT NULL
GROUP BY p.id, p.title
ORDER BY score_medio DESC;
