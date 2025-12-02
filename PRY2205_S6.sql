-- ========== --
--   CASOS
-- ========== --

-- ================================ --
-- Caso 1 : Reportería de Asesorías
-- ================================ --
SELECT
    p.id_profesional                                           AS "ID",
    INITCAP(p.appaterno || ' ' || p.apmaterno || ' ' || p.nombre) 
                                                               AS "PROFESIONAL",

    NVL(b.nro_asesorias_banca, 0)                               AS "NRO ASESORIA BANCA",
    TO_CHAR(NVL(b.total_hon_banca,0), '$999G999G999')          AS "MONTO_TOTAL_BANCA",

    NVL(r.nro_asesorias_retail, 0)                              AS "NRO ASESORIA RETAIL",
    TO_CHAR(NVL(r.total_hon_retail,0), '$999G999G999')         AS "MONTO_TOTAL_RETAIL",

    NVL(b.nro_asesorias_banca, 0) + NVL(r.nro_asesorias_retail, 0)
                                                               AS "TOTAL ASESORIAS",

    TO_CHAR(NVL(b.total_hon_banca,0)+NVL(r.total_hon_retail,0), '$999G999G999')
                                                               AS "TOTAL HONORARIOS"
FROM profesional p
JOIN (
        -- Lista de profesionales que tienen asesorias en Banca
        SELECT id_profesional
        FROM asesoria a
        JOIN empresa e
          ON a.cod_empresa = e.cod_empresa
        WHERE e.cod_sector = 3

        INTERSECT

        -- Lista de profesionales que tienen asesorias en Retail
        SELECT id_profesional
        FROM asesoria a
        JOIN empresa e
          ON a.cod_empresa = e.cod_empresa
        WHERE e.cod_sector = 4
     ) versatiles
   ON p.id_profesional = versatiles.id_profesional
LEFT JOIN (
        -- Resumen por profesional en sector Banca
        SELECT
            a.id_profesional                         AS id_prof_banca,
            COUNT(*)                                 AS nro_asesorias_banca,
            SUM(a.honorario)                         AS total_hon_banca
        FROM asesoria a
        JOIN empresa e
          ON a.cod_empresa = e.cod_empresa
        WHERE e.cod_sector = 3
        GROUP BY a.id_profesional
     ) b
   ON p.id_profesional = b.id_prof_banca
LEFT JOIN (
        -- Resumen por profesional en sector Retail
        SELECT
            a.id_profesional                         AS id_prof_retail,
            COUNT(*)                                 AS nro_asesorias_retail,
            SUM(a.honorario)                         AS total_hon_retail
        FROM asesoria a
        JOIN empresa e
          ON a.cod_empresa = e.cod_empresa
        WHERE e.cod_sector = 4
        GROUP BY a.id_profesional
     ) r
   ON p.id_profesional = r.id_prof_retail
ORDER BY
    p.id_profesional;

-- ================================ --
-- Caso 2 : Resumen de Honorarios
-- ================================ --

/* ----------------------------- */
/*   BORRADO SEGURO DE LA TABLA  */
/* ----------------------------- */
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE REPORTE_MES PURGE';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -942 THEN
            RAISE;
        END IF;
END;
/

/* ----------------------------- */
/*    CREACION TABLA REPORTES    */
/* ----------------------------- */
CREATE TABLE REPORTE_MES (
    id_profesional       NUMBER,
    profesional          VARCHAR2(80),
    profesion            VARCHAR2(40),
    comuna               VARCHAR2(40),
    nro_asesorias        NUMBER,
    total_honorarios     VARCHAR2(15),
    promedio_honorario   VARCHAR2(15),
    minimo_honorario     VARCHAR2(15),
    maximo_honorario     VARCHAR2(15)
);

/* ----------------------------- */
/*      INSERCION DE DATOS       */
/* ----------------------------- */
INSERT INTO REPORTE_MES
SELECT
    p.id_profesional                                            AS id_profesional,
    INITCAP(p.appaterno || ' ' || p.apmaterno || ' ' || p.nombre)
                                                                AS profesional,
    INITCAP(pr.nombre_profesion)                                AS profesion,
    INITCAP(c.nom_comuna)                                       AS comuna,
    COUNT(*)                                                    AS nro_asesorias,

    TO_CHAR(ROUND(SUM(a.honorario)),'$999G999G999')             AS total_honorarios,
    TO_CHAR(ROUND(AVG(a.honorario)),'$999G999G999')             AS promedio_honorario,
    TO_CHAR(ROUND(MIN(a.honorario)),'$999G999G999')             AS minimo_honorario,
    TO_CHAR(ROUND(MAX(a.honorario)),'$999G999G999')             AS maximo_honorario

FROM asesoria a
JOIN profesional p
  ON a.id_profesional = p.id_profesional
JOIN profesion pr
  ON p.cod_profesion = pr.cod_profesion
JOIN comuna c
  ON p.cod_comuna = c.cod_comuna
WHERE
      EXTRACT(YEAR  FROM a.fin_asesoria) =
          EXTRACT(YEAR FROM ADD_MONTHS(SYSDATE, -12))
  AND EXTRACT(MONTH FROM a.fin_asesoria) = 4
GROUP BY
    p.id_profesional,
    p.appaterno,
    p.apmaterno,
    p.nombre,
    pr.nombre_profesion,
    c.nom_comuna;

COMMIT;
/* ----------------------------- */
/* CONSULTA DE VERIFICACION */
/* ----------------------------- */
SELECT
    id_profesional       AS "ID_PROF",
    profesional          AS "NOMBRE_COMPLETO",
    profesion            AS "NOMBRE_PROFESION",
    comuna               AS "NOM_COMUNA",
    nro_asesorias        AS "NRO_ASESORIAS",
    total_honorarios     AS "MONTO_TOTAL_HONORARIOS",
    promedio_honorario   AS "PROMEDIO_HONORARIO",
    minimo_honorario     AS "HONORARIO_MINIMO",
    maximo_honorario     AS "HONORARIO_MAXIMO"
FROM REPORTE_MES
ORDER BY id_profesional;

-- =================================== --
-- Caso 3 : Modificación de Honorarios
-- =================================== --

/* ----------------------------- */
/* REPORTE ANTES DE ACTUALIZAR   */
/* ----------------------------- */
SELECT
    ROUND(SUM(a.honorario)) AS "HONORARIO",
    p.id_profesional        AS "ID_PROFESIONAL",
    p.numrun_prof           AS "NUMRUN_PROF",
    p.sueldo                AS "SUELDO"
FROM profesional p
JOIN asesoria a
    ON p.id_profesional = a.id_profesional
WHERE EXTRACT(MONTH FROM a.fin_asesoria) = 3
  AND EXTRACT(YEAR  FROM a.fin_asesoria) = (EXTRACT(YEAR FROM SYSDATE) - 1)
GROUP BY
    p.id_profesional,
    p.numrun_prof,
    p.sueldo
ORDER BY p.id_profesional;

/* ----------------------------- */
/* ACTUALIZACIÓN DE SUELDOS      */
/* ----------------------------- */
UPDATE profesional p
SET p.sueldo =
    ROUND(
        p.sueldo *
        (
            SELECT CASE
                WHEN SUM(a.honorario) < 1000000 THEN 1.10
                ELSE 1.15
            END
            FROM asesoria a
            WHERE a.id_profesional = p.id_profesional
              AND EXTRACT(MONTH FROM a.fin_asesoria) = 3
              AND EXTRACT(YEAR  FROM a.fin_asesoria) = (EXTRACT(YEAR FROM SYSDATE) - 1)
            GROUP BY a.id_profesional
        )
    )
WHERE p.id_profesional IN (
    SELECT a.id_profesional
    FROM asesoria a
    WHERE EXTRACT(MONTH FROM a.fin_asesoria) = 3
      AND EXTRACT(YEAR  FROM a.fin_asesoria) = (EXTRACT(YEAR FROM SYSDATE) - 1)
);

COMMIT;

/* ----------------------------- */
/* REPORTE DESPUES DE ACTUALIZAR */
/* ----------------------------- */
SELECT
    ROUND(SUM(a.honorario)) AS "HONORARIO",
    p.id_profesional        AS "ID_PROFESIONAL",
    p.numrun_prof           AS "NUMRUN_PROF",
    p.sueldo                AS "SUELDO"
FROM profesional p
JOIN asesoria a
    ON p.id_profesional = a.id_profesional
WHERE EXTRACT(MONTH FROM a.fin_asesoria) = 3
  AND EXTRACT(YEAR  FROM a.fin_asesoria) = (EXTRACT(YEAR FROM SYSDATE) - 1)
GROUP BY
    p.id_profesional,
    p.numrun_prof,
    p.sueldo
ORDER BY p.id_profesional;