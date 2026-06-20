-- =====================================================================
-- seed.sql — Datos de ejemplo del flujo ATS completo
-- =====================================================================
-- Pensado para una base de datos recién migrada (vacía). Inserta un
-- caso end-to-end: empresa -> empleados -> flujo de entrevistas ->
-- posición -> candidatos -> candidaturas -> entrevista.
--
-- Notas:
--  - Nombres de tabla/columna en snake_case (la BD usa @map/@@map).
--  - "updated_at" NO tiene DEFAULT en SQL plano (Prisma lo rellena con
--    @updatedAt). Al insertar en SQL hay que darle valor explícito (NOW()).
--
-- Uso:  docker exec -i <contenedor_db> psql -U <user> -d <db> < seed.sql
-- =====================================================================

BEGIN;

-- 1) Empresa (la descripción de empresa vive aquí, no en position)
INSERT INTO "company" ("name", "description", "updated_at")
VALUES ('TechCorp', 'Empresa de software especializada en plataformas SaaS.', NOW());

-- 2) Tipos de entrevista
INSERT INTO "interview_type" ("name", "description") VALUES
  ('HR Screening', 'Entrevista inicial de RRHH'),
  ('Technical',    'Evaluación técnica en profundidad'),
  ('Cultural Fit', 'Evaluación de encaje cultural con el equipo');

-- 3) Flujo de entrevistas (reutilizable por varias posiciones)
INSERT INTO "interview_flow" ("description", "updated_at")
VALUES ('Standard Engineering Flow', NOW());

-- 4) Pasos del flujo (orden 0,1,2; único por (flujo, orden))
INSERT INTO "interview_step" ("interview_flow_id", "interview_type_id", "name", "order_index") VALUES
  ((SELECT id FROM "interview_flow" WHERE description = 'Standard Engineering Flow'),
   (SELECT id FROM "interview_type"  WHERE name = 'HR Screening'),  'Screening RRHH',      0),
  ((SELECT id FROM "interview_flow" WHERE description = 'Standard Engineering Flow'),
   (SELECT id FROM "interview_type"  WHERE name = 'Technical'),     'Entrevista técnica',  1),
  ((SELECT id FROM "interview_flow" WHERE description = 'Standard Engineering Flow'),
   (SELECT id FROM "interview_type"  WHERE name = 'Cultural Fit'),  'Encaje cultural',     2);

-- 5) Empleados de la empresa
INSERT INTO "employee" ("company_id", "name", "email", "role", "updated_at") VALUES
  ((SELECT id FROM "company" WHERE name = 'TechCorp'), 'Ana Reclutadora',  'ana@techcorp.com',   'RECRUITER',      NOW()),
  ((SELECT id FROM "company" WHERE name = 'TechCorp'), 'Bruno Entrevista', 'bruno@techcorp.com', 'INTERVIEWER',    NOW()),
  ((SELECT id FROM "company" WHERE name = 'TechCorp'), 'Carla Manager',    'carla@techcorp.com', 'HIRING_MANAGER', NOW());

-- 6) Posición (oferta) abierta y visible
INSERT INTO "position" (
  "company_id", "interview_flow_id", "title", "description", "status", "is_visible",
  "location", "salary_min", "salary_max", "employment_type", "application_deadline", "updated_at"
) VALUES (
  (SELECT id FROM "company" WHERE name = 'TechCorp'),
  (SELECT id FROM "interview_flow" WHERE description = 'Standard Engineering Flow'),
  'Senior Backend Engineer',
  'Diseño y desarrollo de servicios backend en Node.js/TypeScript.',
  'OPEN', true, 'Madrid', 45000.00, 60000.00, 'FULL_TIME', DATE '2026-09-30', NOW()
);

-- 7) Candidatos
INSERT INTO "candidate" ("first_name", "last_name", "email", "phone", "address") VALUES
  ('Diego', 'García', 'diego.garcia@example.com', '600111222', 'Calle A 1, 28001 Madrid'),
  ('Elena', 'Ruiz',   'elena.ruiz@example.com',   '600333444', 'Calle B 2, 08001 Barcelona');

-- 8) Candidaturas a la posición (única por (posición, candidato))
INSERT INTO "application" ("position_id", "candidate_id", "status", "notes") VALUES
  ((SELECT id FROM "position"  WHERE title = 'Senior Backend Engineer'),
   (SELECT id FROM "candidate" WHERE email = 'diego.garcia@example.com'),
   'APPLIED', 'Candidatura recibida vía web'),
  ((SELECT id FROM "position"  WHERE title = 'Senior Backend Engineer'),
   (SELECT id FROM "candidate" WHERE email = 'elena.ruiz@example.com'),
   'INTERVIEWING', 'En proceso de entrevistas');

-- 9) Entrevista técnica de Elena, conducida por Bruno (score 0-100)
INSERT INTO "interview" (
  "application_id", "interview_step_id", "employee_id", "interview_date", "result", "score", "notes"
) VALUES (
  (SELECT a.id FROM "application" a
     JOIN "candidate" c ON c.id = a.candidate_id
    WHERE c.email = 'elena.ruiz@example.com'),
  (SELECT id FROM "interview_step" WHERE name = 'Entrevista técnica'),
  (SELECT id FROM "employee" WHERE email = 'bruno@techcorp.com'),
  DATE '2026-06-15', 'PASSED', 85, 'Buen dominio técnico, comunica con claridad.'
);

COMMIT;
