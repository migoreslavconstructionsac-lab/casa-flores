# CASA FLORES | Gestión inmobiliaria familiar

Versión 1.1, diciembre 2026. Proyecto web estático con modo de demostración local y modo privado conectado a Supabase. La interfaz está en `public/`; SQL y este manual quedan fuera del sitio publicado.

## 1. Prueba sin cuenta (solo datos ficticios)

Descomprime el ZIP. En la carpeta del proyecto, ejecuta `python -m http.server 8000 --directory public` y abre http://localhost:8000. No necesitas instalar bibliotecas. El modo demostración guarda datos en el navegador (localStorage e IndexedDB), no los sincroniza y no es un sistema de seguridad real. No ingreses datos reales. Para volver a los ejemplos, elimina los datos del sitio en la configuración del navegador. Si Python no está instalado, utiliza una extensión de servidor local, por ejemplo Live Server de VS Code.

## 2. Activar el modo privado

1. Crea un proyecto NUEVO en https://supabase.com/dashboard. Conserva la contraseña de la base fuera del repositorio.
2. Abre SQL Editor, pega `database.sql` completo y ejecútalo. El estado inicial contiene solamente las 15 unidades aprobadas y no incluye inquilinos de ejemplo ni saldos ficticios. SQL crea roles, RPC, auditoría, control de versiones, bucket privado y restricciones de cierre mensual.
3. En Authentication > Users crea manualmente las tres cuentas (administrador, padre y madre) con correos reales y contraseñas distintas y fuertes. Desactiva el registro público de usuarios; no habilites login anónimo. Copia sus UUID. En SQL Editor ejecuta, sustituyendo cada UUID por el real:

```sql
insert into public.cf_members(user_id,role) values
 ('UUID-ADMIN','admin'),
 ('UUID-PADRE','viewer'),
 ('UUID-MADRE','viewer');
```

4. En la configuración del proyecto Supabase copia Project URL y la clave **publishable** (o anon legacy). Edita `public/config.js`:

```js
window.CASA_CONFIG = { url: "https://TU-PROYECTO.supabase.co", key: "TU-CLAVE-PUBLICABLE" };
```

Nunca coloques claves `service_role`, secret keys, contraseñas, DNI, documentos, fotos ni saldos en GitHub. La clave publishable es pública por diseño; los permisos se controlan en el servidor. El navegador no necesita credenciales de la base. La app usa REST de Supabase. El estado se carga al iniciar sesión, se sincroniza cada 30 segundos y puede refrescarse manualmente. Si dos dispositivos administradores editan a la vez, la segunda escritura recibe un conflicto de versión; actualiza y vuelve a introducir el cambio.

5. Comprueba localmente: inicia sesión como administrador; crea un inquilino de prueba, un contrato y un gasto con un comprobante ficticio; verifica el timestamp. Inicia sesión como viewer en una ventana privada distinta: debe poder leer pero no guardar ni subir archivos. Un usuario sin `cf_members` debe ser rechazado; también deben rechazarse solicitudes anónimas al bucket. Revisa la política de acceso antes de incorporar datos reales. El SQL se entrega para instalar, pero no se ha ejecutado contra un proyecto remoto de tu propiedad.

## 3. Publicar con GitHub + Cloudflare Pages

Crea un repositorio **privado** en GitHub y sube los archivos descomprimidos conservando la carpeta `public`. Conecta el repositorio a Cloudflare Pages (Workers & Pages > Create > Pages > Connect to Git). Elige rama `main`, framework None, comando de build vacío y directorio de salida `public`. Si prefieres Workers Static Assets, configura solamente esa misma carpeta como directorio de recursos estáticos. No publiques el SQL ni el README como parte del sitio. La URL HTTPS de Cloudflare permite usar la PWA y la cámara. En Supabase Authentication configura Site URL a la URL real publicada. No hay que alojar datos personales en GitHub. Si usas GitHub Pages para una maqueta, usa solo datos ficticios; para producción se recomienda el alojamiento anterior.

Referencias oficiales:
- https://developers.cloudflare.com/pages/framework-guides/deploy-anything/
- https://developers.cloudflare.com/pages/configuration/git-integration/github-integration/
- https://supabase.com/docs/guides/auth
- https://supabase.com/docs/guides/storage/security/access-control

## 4. Primeros pasos de uso

- **Documentos de la casa:** apartado independiente por año (selector superior) con categorías Autovalúo, Impuesto predial, Arbitrios, Otros impuestos, Agua, Electricidad, Internet, Gas, Escrituras y títulos, Documentos municipales, Seguros y Otros. Registra título, fecha del documento, periodo, entidad, número, importe referencial, estado y observaciones; adjunta PDF o fotos. Puedes vincular un gasto existente y consultar comprobantes ya subidos en Gastos sin volver a cargar ni contabilizar el pago. Los documentos son un archivo, no generan movimientos financieros. Permite archivar documentos de periodos cerrados sin alterar las finanzas. El ZIP anual contiene fichas, índice y archivos (incluidos los comprobantes de gastos del año y los vinculados). La exportación Excel y el respaldo general incluyen estas fichas. Solo administrador registra y adjunta; viewers consultan y descargan documentos individuales. Fechas de subida del servidor en producción.
- Si ya instalaste la versión 1.0 en Supabase, ejecuta nuevamente `database.sql` completo antes de publicar 1.1 (amplía la restricción de tipos y agrega `houseDocs` si no existe, sin borrar los registros anteriores). Conserva una copia de respaldo previa.

- Configuración: registra saldo general inicial al 30/09/2026, datos del arrendador, dirección, deudas iniciales, personas que aportan y reglamento real. No se han supuesto saldos ni identidad real del arrendador. El único saldo general es un registro contable manual, no una conexión automática a la cuenta bancaria. El valor de terreno y construcción se introduce en Finanzas > Balance general > Registrar activo.
- Habitaciones: plano vertical aprobado con los nombres permanentes; oficinas sin número y escalera a la derecha de 305. Las 15 unidades numeradas se consideran alquilables (incluidas cochera y depósito). No se afirma que estén actualmente ocupadas.
- Inquilinos: registra una persona una sola vez; luego crea el contrato desde Habitaciones o Documentos. Indica las fechas efectivas, cuota, servicios, garantía y días de aviso. Puedes ajustar la cuota del primer/último mes, pues las obligaciones son por mes calendario y no se prorratean automáticamente. El historial se conserva al terminar el contrato. Los cambios de precio se guardan por mes de vigencia. El mismo inquilino puede tener varios contratos históricos.
- Cobranzas: selecciona el mes abonado y la fecha real de cobro; los pagos parciales y adelantados se asignan a una mensualidad concreta. Si se paga más de un mes, registra cada asignación. Se rechaza el exceso de una cuota. No se generan cargos de fechas fuera de octubre 2026–diciembre 2100.
- Garantías: registra por separado recepción, descuentos justificados y devolución; los descuentos no son otra entrada de efectivo. Adjunta las evidencias. La liquidación PDF muestra el saldo. El desgaste normal no debe descontarse automáticamente. La app no decide qué constituye un daño.
- Inspecciones: en la ficha de habitación, sube fotos Antes, Durante y Después por contrato. También puedes hacerlo desde el expediente. Cada archivo conserva fecha y hora del servidor en producción, usuario, etapa y comentario. En demostración el timestamp procede del dispositivo. Las fotos se muestran en hora de Lima. Usa el botón de cámara o el selector de archivos. No se sobrescriben fotos ni documentos anteriores.
- Gastos: registra fecha, mes de imputación, clasificación, monto, estado pagado, comprobante y observaciones. Agua, electricidad e internet se clasifican como Casa general por defecto; se mantienen separados de los gastos directos de alquiler. Sube boleta/factura por cámara o archivo. Si falla una carga, el gasto ya registrado se conserva y el archivo puede volver a adjuntarse. Los gastos no pagados son obligaciones; la depreciación no es salida de caja ni pasivo. Registra los pagos de gastos editando su estado y fecha (en periodo abierto).
- Aportes: Liliana, Víctor, Sandy, Lely, Miki u Otros. Los aportes se mantienen separados de la renta. Si una entrada ya se registró como aporte o alquiler, no la dupliques como movimiento de caja.
- Cierre mensual: solo administrador; exige motivo para cerrar/reabrir. No se permite modificar los movimientos del periodo cerrado sin reapertura previa. Los cobros posteriores de mensualidades cerradas requieren reabrir el mes de obligación en esta versión. La auditoría conserva un registro de las anulaciones. El cierre no es un libro contable legal ni una instantánea certificada.
- Finanzas: estado de resultados de gestión, balance patrimonial, flujo de caja, cuentas por cobrar, presupuesto, comparativo anual y rentabilidad. Los gráficos se recalculan con cada registro y selección de periodo. Los aportes se muestran en el consolidado de gestión, no como ingreso por renta. Las inversiones no se capitalizan automáticamente; actualiza los activos declarados. La cuenta de efectivo es única. Los indicadores de retorno son orientativos, con resultado directo anualizado, no una TIR ni ROI atribuible a un proyecto específico. La cuenta general descuenta las garantías para mostrar el saldo libre. El saldo no descuenta otras reservas no registradas.
- PDFs: el sistema genera contrato, reglamento y constancia de pago desde la ficha. Descarga, revisa, imprime, firma y sube las versiones firmadas. El contrato es un **modelo referencial no revisado por abogado**. Define las cláusulas específicas y el reglamento real antes de firmar. Las constancias no sustituyen comprobantes tributarios cuando correspondan. No hay firma digital certificada. Los PDFs se generan localmente sin enviar información a terceros.
- Centro de descargas (al pie de todas las vistas): resumen PDF y Excel .xlsx con datos completos y hoja del mes; ZIP de fotos o documentación y respaldo de JSON+Excel+originales reservado al administrador. Guarda las descargas en un lugar protegido. Los respaldos son de exportación/custodia, no incluyen restaurador automático ni las cuentas de Auth. La restauración debe hacerse manualmente y de forma controlada con un administrador técnico. Las exportaciones grandes consumen memoria del dispositivo; fracciona archivos si el dispositivo no soporta un ZIP grande.
- Modo sencillo por defecto para viewers. Modo avanzado para administrador; ambos pueden cambiar la vista sin elevar permisos. Tus padres tienen acceso de consulta a las fichas y a reportes, sin escritura ni ZIP completo. La instalación PWA se hace desde el menú del navegador; iOS: Safari > Compartir > Agregar a pantalla de inicio. La PWA almacena solo la interfaz; requiere conexión para datos reales, no ofrece edición offline. Los avisos son dentro del sistema, no WhatsApp, correo ni notificaciones push.

## 5. Seguridad, límites y próximos pasos

- Auth y control de escritura mediante roles del servidor; las tablas no tienen permisos directos para usuarios normales. Los archivos tienen bucket privado y su metadata se registra con timestamp del servidor. El SQL contempla validaciones estructurales, concurrencia y cierre básico; el administrador es de confianza. El modelo de estado JSON simplifica el despliegue familiar, no es un ERP contable de partida doble ni un backend multiempresa aislado. Las unidades adicionales comparten el mismo ámbito familiar y la cuenta general. La auditoría técnica de `cf_audit` conserva actor y fecha de servidor, mientras que la interfaz muestra la auditoría de la aplicación. En producción revisa también los logs del servidor.
- La primera versión no incluye avisos fuera de la plataforma, conciliación automática con bancos, compresión automática de imágenes, administración de cuentas desde la interfaz, importación masiva ni restauración automática. Usa archivos de hasta 20 MB; si se agota almacenamiento debes ampliarlo o gestionar archivos mediante el administrador técnico. La descarga de fotos es privada, pero las copias descargadas quedan en el dispositivo.
- No es asesoramiento contable o jurídico. Para estados certificados o tributación consulta un contador. Los valores patrimoniales son editables y el balance es un estado de gestión, no estados bajo NIIF. Antes de almacenar documentos personales en producción, revisa política de privacidad, permisos, retención, recuperación, seguridad de contraseñas y procedimiento de eliminación de datos conforme a normativa aplicable. Haz backups periódicos y prueba la restauración antes de usarlo como registro único.

## 6. Verificación realizada en esta entrega

Se verificó sintaxis JavaScript y lógica de cálculos, generación HTML, restricciones de periodos, roles de demostración y exportadores mediante Node.js; se abrió el archivo XLSX con un lector y se validaron PDF y ZIP generados. El navegador del entorno de desarrollo bloqueó la navegación local por su política de administración: no se completó la prueba visual ni la prueba de carga de archivos extremo a extremo. Tampoco se ejecutó el SQL en Supabase ni se publicó en GitHub/Cloudflare. Antes de usar datos reales, completa las pruebas del apartado 2. La vista independiente HTML que acompaña el proyecto es solo demostrativa; algunos navegadores restringen IndexedDB o descargas al abrir archivos locales, por lo que se recomienda el servidor local para probar todas las funciones.
