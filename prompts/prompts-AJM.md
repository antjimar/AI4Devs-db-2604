# Prompts — Modelo de datos de LTI (ejercicio de base de datos)

**Autor:** Antonio Jiménez Martínez (AJM)
**Asistente:** Claude Code (modelo Claude Opus 4.8)
**Ejercicio:** AI4Devs — Módulo de Bases de Datos — Modelo de datos de LTI (ATS)

> **Regla de oro del módulo:** la IA propone el *cómo* (sintaxis Prisma/SQL), pero el *qué* y las decisiones de diseño (normalización, cardinalidades, índices) las defino yo. Ninguna migración se aplica sin revisar antes el SQL generado.

Estos son los prompts que he usado, en orden, organizados por fases. Cada prompt va con una nota de **Por qué** lo planteé así. Son la versión destilada y reutilizable del proceso conversacional con el que construí la entrega; no el volcado literal del chat.

---

## Fase 0 — Contexto y exploración (solo lectura)

```text
Vamos a trabajar el modelo de datos del backend de LTI, un ATS (Applicant
Tracking System). Antes de escribir nada, explora el código actual (solo
lectura) y resúmeme:

- El schema actual en backend/prisma/schema.prisma: qué modelos hay, qué
  campos y qué relaciones.
- Si hay migraciones previas en backend/prisma/migrations.
- Cómo se conecta el proyecto a Postgres (docker-compose.yml y .env).

Te paso también el ERD del enunciado en formato Mermaid (entidades COMPANY,
EMPLOYEE, POSITION, INTERVIEW_FLOW, INTERVIEW_STEP, INTERVIEW_TYPE,
CANDIDATE, APPLICATION, INTERVIEW). Compáralo con el schema actual y dime
qué entidades hay que añadir y cuáles ya existen.

No generes todavía ni el schema ni la migración.
```

**Por qué:** quiero que parta del estado real del repo y no de suposiciones. La comparación ERD ↔ schema actual es clave porque el `Candidate` ya existe (con más campos que en el ERD) y hay tablas (`Education`, `WorkExperience`, `Resume`) que no están en el ERD pero no quiero perder.

---

## Fase 1 — Decisiones de diseño (análisis, sin código)

```text
Antes de tocar el schema, fijemos las decisiones de diseño. El enunciado
pide aplicar buenas prácticas que el ERD no trae (normalización e índices).
Quiero tu análisis razonado sobre:

1. Cardinalidades dudosas del ERD: POSITION—INTERVIEW_FLOW e
   INTERVIEW—INTERVIEW_STEP aparecen como 1:1. ¿Tiene sentido o conviene
   pasarlas a N:1 (un flujo se reutiliza en varias posiciones; un paso, en
   varias entrevistas)? Justifícalo.
2. Campos de estado/rol que el ERD modela como string (Position.status,
   Application.status, Interview.result, Employee.role, employment_type):
   ¿cuáles conviene convertir en enum y con qué valores?
3. Normalización (3FN): ¿hay dependencias transitivas? En concreto
   Position.companyDescription describe a la EMPRESA, no a la posición.
   Propónme cómo corregirlo.
4. Integridad y GDPR: ¿cómo modelar el borrado? Si se borra un candidato,
   por el derecho al olvido habría que borrar TODA su información asociada.
5. Qué índices y qué restricciones de unicidad de negocio añadirías, y
   qué reglas de integridad (CHECK) no se pueden expresar en Prisma.

Devuélvemelo como una lista de decisiones, una recomendación por punto.
Sé concreto, sin generalidades.
```

**Por qué:** esta fase es la que de verdad puntúa: el ERD viene "crudo" y lo que se valora es el criterio para mejorarlo. Cierro las decisiones (N:1, enums, normalización 3FN, política de borrado, índices, CHECK) antes de generar nada, para que el schema sea consecuencia de decisiones y no al revés.

---

## Fase 2 — Schema de Prisma

```text
Eres un experto en diseño de bases de datos relacionales con Prisma y
PostgreSQL. Con las decisiones que hemos cerrado, actualiza
backend/prisma/schema.prisma:

- Conserva Candidate, Education, WorkExperience y Resume; añade a Candidate
  la relación con Application.
- GDPR: al borrar un candidato, borra en cascada Education, WorkExperience,
  Resume y Application (onDelete: Cascade en todas).
- Añade Company, Employee, Position, InterviewFlow, InterviewStep,
  InterviewType, Application e Interview.
- Mueve la descripción de empresa: NO en Position (era companyDescription),
  sino en Company.description (evita la dependencia transitiva, 3FN).
- Relaciones Position→InterviewFlow e Interview→InterviewStep en N:1.
- Enums: EmployeeRole, PositionStatus, EmploymentType, ApplicationStatus,
  InterviewResult.
- Tipos precisos: @db.VarChar(n), @db.Text para textos largos,
  Decimal(10,2) para salarios, @db.Date para fechas.
- Nombres de tabla y columna en snake_case usando @map/@@map (incluidos los
  nombres de tipo de los enums), manteniendo los campos en camelCase en
  Prisma para no romper el cliente.
- Índices en todas las FK y en columnas de filtro/orden. Usa índices
  COMPUESTOS donde el patrón de consulta lo justifique: en Position
  [status, isVisible] (listado de ofertas abiertas y visibles) y en Employee
  [companyId, isActive], en lugar de índices sueltos sobre booleanos.
- Unicidad de negocio: @@unique([interviewFlowId, orderIndex]) y
  @@unique([positionId, candidateId]).
- createdAt/updatedAt en las entidades nuevas y reglas onDelete/onUpdate
  explícitas (Restrict para proteger datos de configuración/histórico;
  Cascade en la composición candidato→sus datos).

Al terminar, ejecuta `prisma validate` y `prisma format`.
```

**Por qué:** doy el detalle técnico exacto (normalización, GDPR, snake_case, enums, índices compuestos, reglas de borrado) para que la implementación sea fiel a las decisiones. El `@map` me deja una BD en snake_case "clásico" sin romper el código que usa el cliente de Prisma en camelCase.

---

## Fase 3 — Migración con revisión del SQL

```text
Genera la migración SIN aplicarla todavía:

  npx prisma migrate dev --name init_ats_data_model --create-only

Como no había migraciones previas, esta migración inicial crea TODO el
esquema (las 4 tablas base + las nuevas). Revisa el SQL generado y dime:
- ¿Hay alguna operación destructiva (DROP TABLE/COLUMN, ALTER TYPE que
  trunque)? En una migración inicial no debería; confírmalo.
- ¿Están todos los índices, FKs y los onDelete en CASCADE de los hijos del
  candidato?

A continuación, edita el migration.sql para añadir a mano los CHECK que
Prisma no genera (usa los nombres de columna en snake_case):
- position: salary_min >= 0, salary_max >= 0, salary_min <= salary_max.
- interview: score entre 0 y 100.
- interview_step: order_index >= 0.

No apliques nada hasta que yo revise el SQL final.
```

**Por qué:** es el punto crítico del módulo —generar migraciones es fácil, el riesgo está en aplicarlas sin leerlas—. El `--create-only` me deja revisar y añadir los CHECK a mano antes de tocar la base de datos.

---

## Fase 4 — Aplicar y verificar en PostgreSQL

```text
Levanta la base de datos con docker-compose y aplica la migración con
`prisma migrate deploy`. Después verifícame contra PostgreSQL (psql o
PGAdmin):

- Las 12 tablas del modelo y los 5 enums.
- Los CHECK constraints y las FKs.
- Que `prisma migrate status` no detecta drift.
- PRUEBA de GDPR: borra un candidato con datos asociados y confirma que se
  borran en cascada su formación, experiencia, CV, candidaturas y
  entrevistas (sin error de RESTRICT).
- PRUEBA de restricciones: que los CHECK y los @@unique rechazan datos
  inválidos (salario negativo, score>100, candidatura duplicada, rol fuera
  del enum).

Confírmame que la estructura es correcta.
```

**Por qué:** el enunciado pide verificar con herramienta visual que la conexión funciona y la estructura es correcta. Quiero la comprobación objetiva sobre la BD real, y en particular que la política de borrado GDPR y las restricciones se comportan como espero, no sólo que "compila".

---

## Fase 5 — Datos de prueba y consultas

```text
Crea dos ficheros en backend/prisma (en snake_case):

- seed.sql: un caso end-to-end (empresa con descripción, empleados, flujo
  con sus pasos, una posición, dos candidatos con su dirección, sus
  candidaturas y una entrevista con score). Recuerda que updated_at no tiene
  DEFAULT en SQL plano.
- queries.sql: consultas representativas que validen el modelo y usen los
  índices (pipeline de una posición, ofertas abiertas con nº de
  candidaturas, detalle de entrevistas con join de varias tablas, CTE +
  ROW_NUMBER para el último paso alcanzado, y candidatos con su dirección).

Ejecútalos y enséñame los resultados.
```

**Por qué:** cierro el loop con datos reales: que el seed entre, que las consultas devuelvan resultados y que el modelo normalizado se consulte con comodidad.

---

## Fase 6 — Higiene del repositorio (secretos)

```text
El repositorio base trae un .env con credenciales reales versionado. Eso es
una mala práctica de gestión de secretos. Sácalo del control de versiones
sin borrarlo del disco, ignóralo en .gitignore y deja un .env.example con
valores de plantilla.
```

**Por qué:** [docs/1] es explícito: "Secrets management… Nunca .env en producción". Aunque venga del repo base, dejar una contraseña commiteada es justo lo que el módulo enseña a evitar.

---

## Nota de transparencia sobre el proceso

- Trabajé con un flujo por fases con puertas de revisión: nunca pasé a generar el schema sin cerrar antes las decisiones de diseño, ni apliqué la migración sin revisar el SQL.
- Diferencias conscientes frente al ERD original, como mejora de normalización e integridad (no copia literal): las dos relaciones 1:1 → N:1, los enums, los CHECK, la normalización de `companyDescription` a `Company`, y la política de borrado en cascada por GDPR.
- Al no existir migraciones previas, la migración inicial crea el esquema completo (las 4 tablas base + las nuevas); es lo correcto para reproducir la BD desde cero.
- La BD usa snake_case (vía `@map`/`@@map`) manteniendo el cliente Prisma en camelCase.
- Verifiqué la estructura contra un PostgreSQL real (docker-compose), comprobando tablas, enums, índices y CHECK, probando que las restricciones rechazan datos inválidos y que el borrado en cascada GDPR funciona.
- La entrega se ciñe a lo pedido (schema, migración y prompts); `seed.sql` y `queries.sql` se añaden como apoyo a la verificación.
