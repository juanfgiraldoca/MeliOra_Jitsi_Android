# MeliOra Jitsi Android — baseline de mantenimiento

Este directorio contiene herramientas y evidencia pequeña de A5-A6-PREP-01/02 y MAINT-01. El resto del árbol procede del archivo upstream Jitsi Meet `mobile-sdk-13.1.1`, commit `1a308a6873098c038cf264f3d8f5378bb975601b`. No incluye una modificación audiovisual: el selector es un prototipo aislado, no se integra al código de Jitsi. A4-NET-02B permanece abierto. El consumidor Debug compiló; no se probó ejecución AV. El riesgo residual JS/JNI fue aceptado para preparar el laboratorio, no para integración de producción.

## Referencia y procedencia
- Fuente HTTPS: https://codeload.github.com/jitsi/jitsi-meet/tar.gz/1a308a6873098c038cf264f3d8f5378bb975601b
- SHA256 tar: `d2e92431b16ee1e1c507c94033e343d5fc0f02d5916827e9dda7923fbe9816c5`.
- `evidence/upstream-source-tree.json` conserva las huellas y modos de todas las fuentes del tar, incluida la raíz `.gitignore` original. El `.gitignore` de la raíz es la única modificación de un archivo upstream en el primer baseline; `evidence/ignore-merge.json` documenta las excepciones. Los `.gitignore` anidados y las licencias originales permanecen intactos.
- `evidence/accepted-reference.json`, `aar-pom-matrix.tsv`, `source-anchors.txt` y `selector-tests.txt` conservan los resultados relevantes; las evidencias completas, herramientas Windows, backups y entregas Android se conservan en el paquete privado `A5_A6_MAINT_01.zip` fuera del repositorio. No subir dicho ZIP completo ni inventarios vivos a GitHub.
- `CONTRATO_A5_A6.md` es la propuesta técnica previa; su mención al inspector antiguo describe PREP-02 histórico. La revisión vigente del inspector es R1 y está en el paquete privado.
- Licencias y atribuciones upstream permanecen en sus rutas originales. Las herramientas de mantenimiento no alteran las licencias de Jitsi ni convierten contenido de terceros en propiedad de MeliOra. No se incluyen binarios BFL ni código de la aplicación Android host.

## Herramientas
Desde esta carpeta, `sha256sum -c SHA256SUMS` comprueba los archivos de mantenimiento. Desde Linux con Node 24.16.0, `node --test selector/camera-selector.test.mjs` ejecuta las pruebas del prototipo sin npm install ni cámara. `tools/env_wsl.sh` se usa mediante `source`, no modifica perfiles. `tools/source_anchors_R1.sh` inspecciona el original instalado.

`tools/prepare_source.sh` y `tools/rebuild_original_R1.sh` se reservan para reconstrucción original futura autorizada en laboratorio NUEVO. No ejecutar ahora; nunca contra source-meliora. `tools/RESUME_ORIGINAL_PUBLISH_R1.sh` es histórico, solo sirve para el incidente exacto de publicación original. `tools/publish_local_only_R1.init.gradle` restringe coordenadas originales y publicación al Maven local: no es un guard custom. Ver BUILD_REFERENCE.md y el paquete privado para pasos y precondiciones completas.

## Política
No instalar dependencias, publicar artefactos, modificar el motor WebRTC ni sustituir el SDK oficial sin nuevo contrato. Mantener las variantes custom en coordenadas Maven nuevas y repositorio local separado. Cada cambio futuro de Java, TypeScript o node_modules debe persistir como patchset reproducible, con hashes, tests y rollback. No guardar secretos, cachés, builds, dependencias instaladas, APK/AAR generados, datos clínicos ni inventarios personales. Git es para versionar fuentes, no para guardar el tar completo ni respaldar WSL.
