# Documentación de Tumble Rush

Índice y orden de lectura de los informes, la galería y los datos de referencia.

| Documento | Estado | Para qué |
| --- | --- | --- |
| [`Datos_circuitos.md`](Datos_circuitos.md) | Vigente | Fuente única de longitudes, medallas, configuración, recuentos y resultados de la batería. |
| [`Capturas.md`](Capturas.md) | Vigente | Galería comentada de las capturas propias, con su estado y sus datos sintéticos. |
| [`Segunda_iteracio.md`](Segunda_iteracio.md) | Vigente | Informe de seguimiento: estado de la entrega, sistemas, arquitectura y verificación. |
| [`Torneo_cuatro_circuitos.md`](Torneo_cuatro_circuitos.md) | Vigente | Detalle de los cinco circuitos del torneo, en orden de ronda. |
| [`Lan.md`](Lan.md) | Vigente | Torneo en red local: sala, rondas, puntos, diagnóstico y límites. |
| [`Arquitectura.md`](Arquitectura.md) | Vigente | Mapa de scripts, autoloads, grupos y qué tocar para añadir contenido. |
| [`Ideas_Mejora.md`](Ideas_Mejora.md) | Banco | Propuestas para futuras iteraciones; lo ya hecho queda marcado. |
| [`Primera_entrega.md`](Primera_entrega.md) | Histórico | Informe cerrado de la primera entrega; no se reescribe con datos nuevos. |
| [`../CONTRIBUTING.md`](../CONTRIBUTING.md) | Proceso | Convención de commits, tests, hooks y documentación que hay que actualizar. |

## Orden de lectura

1. [`../README.md`](../README.md) — qué es el juego, cómo se ejecuta y qué contiene.
2. [`Datos_circuitos.md`](Datos_circuitos.md) — cifras compartidas; el resto de documentos enlaza aquí.
3. [`Segunda_iteracio.md`](Segunda_iteracio.md) — estado y verificación de la entrega actual.
4. [`Torneo_cuatro_circuitos.md`](Torneo_cuatro_circuitos.md) — recorrido detallado de los circuitos.
5. [`Capturas.md`](Capturas.md) — galería visual.
6. [`Ideas_Mejora.md`](Ideas_Mejora.md) — siguientes pasos propuestos.
7. [`Primera_entrega.md`](Primera_entrega.md) — contexto histórico.
8. [`Arquitectura.md`](Arquitectura.md) — mapa del código, autoloads y grupos.
9. [`Lan.md`](Lan.md) — torneo en red local.

Las cifras de producción de actos (losas, pinchos, alturas y tuning) viven en el informe del torneo; las cifras compartidas y los resultados de la batería, solo en `Datos_circuitos.md`. Las capturas se regeneran con [`../proyecto/tools/capture_docs.gd`](../proyecto/tools/capture_docs.gd).
