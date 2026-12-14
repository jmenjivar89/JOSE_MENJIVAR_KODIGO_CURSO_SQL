--#####creacion del esquema de base de datos
SELECT DB_NAME() AS BaseDatosActual;

IF SCHEMA_ID(N'GlobalTech_STG') IS NULL EXEC(N'CREATE SCHEMA [GlobalTech_STG]');
IF SCHEMA_ID(N'GlobalTech_DW') IS NULL EXEC(N'CREATE SCHEMA [GlobalTech_DW]');
IF SCHEMA_ID(N'GlobalTech_ETL') IS NULL EXEC(N'CREATE SCHEMA [GlobalTech_ETL]');
IF SCHEMA_ID(N'GlobalTech_BI') IS NULL EXEC(N'CREATE SCHEMA [GlobalTech_BI]');

SELECT name AS EsquemaProyecto
FROM sys.schemas
WHERE name IN (N'GlobalTech_STG',N'GlobalTech_DW',N'GlobalTech_ETL',N'GlobalTech_BI')
ORDER BY name;


----####creacion de los datos de pruebas

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
IF OBJECT_ID(N'GlobalTech_STG.Producto',N'U') IS NULL
CREATE TABLE GlobalTech_STG.Producto(
 ProductoID int NOT NULL PRIMARY KEY, Nombre nvarchar(100) NULL,
 Categoria nvarchar(60) NULL, Marca nvarchar(60) NULL, CostoEstandar decimal(12,2) NOT NULL
);
IF OBJECT_ID(N'GlobalTech_STG.Cliente',N'U') IS NULL
CREATE TABLE GlobalTech_STG.Cliente(ClienteID int NOT NULL PRIMARY KEY, Nombre nvarchar(100) NULL, Segmento nvarchar(50) NULL);
IF OBJECT_ID(N'GlobalTech_STG.Sucursal',N'U') IS NULL
CREATE TABLE GlobalTech_STG.Sucursal(SucursalID int NOT NULL PRIMARY KEY, Nombre nvarchar(100) NULL, Region nvarchar(50) NULL);
IF OBJECT_ID(N'GlobalTech_STG.Vendedor',N'U') IS NULL
CREATE TABLE GlobalTech_STG.Vendedor(VendedorID int NOT NULL PRIMARY KEY, Nombre nvarchar(100) NULL, Equipo nvarchar(50) NULL);
IF OBJECT_ID(N'GlobalTech_STG.VentaRaw',N'U') IS NULL
CREATE TABLE GlobalTech_STG.VentaRaw(
 SourceRowId bigint NOT NULL PRIMARY KEY,
 PedidoID bigint NOT NULL, Linea int NOT NULL,
 FechaTexto varchar(20) NULL, ProductoID int NULL, ClienteID int NULL,
 SucursalID int NULL, VendedorID int NULL,
 CantidadTexto varchar(20) NULL, PrecioTexto varchar(30) NULL,
 CostoTexto varchar(30) NULL, Estado varchar(30) NULL,
 ExtraidoUTC datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME()
);
GO
-- Tabla auxiliar de números 1..100000, independiente de las tablas del sistema.
IF OBJECT_ID(N'GlobalTech_STG.Numero',N'U') IS NULL
BEGIN
 CREATE TABLE GlobalTech_STG.Numero(N int NOT NULL PRIMARY KEY);
 ;WITH D AS (SELECT n FROM (VALUES(0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) v(n))
 INSERT GlobalTech_STG.Numero(N)
 SELECT 1+a.n+10*b.n+100*c.n+1000*d.n+10000*e.n
 FROM D a CROSS JOIN D b CROSS JOIN D c CROSS JOIN D d CROSS JOIN D e;
END;
GO

---####MODELO Estrella
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
IF OBJECT_ID(N'GlobalTech_DW.DimFecha',N'U') IS NULL
CREATE TABLE GlobalTech_DW.DimFecha(
 FechaKey int NOT NULL PRIMARY KEY, Fecha date NOT NULL UNIQUE,
 Anio smallint NOT NULL, Mes tinyint NOT NULL CHECK(Mes BETWEEN 1 AND 12),
 Trimestre tinyint NOT NULL CHECK(Trimestre BETWEEN 1 AND 4),
 AnioMes int NOT NULL, InicioMes date NOT NULL,
 CHECK(FechaKey=CONVERT(int,CONVERT(char(8),Fecha,112)))
);
IF OBJECT_ID(N'GlobalTech_DW.DimProducto',N'U') IS NULL
CREATE TABLE GlobalTech_DW.DimProducto(
 ProductoKey int IDENTITY(1,1) NOT NULL PRIMARY KEY,
 ProductoID int NOT NULL UNIQUE, Nombre nvarchar(100) NOT NULL,
 Categoria nvarchar(60) NOT NULL, Marca nvarchar(60) NOT NULL
);
IF OBJECT_ID(N'GlobalTech_DW.DimCliente',N'U') IS NULL
CREATE TABLE GlobalTech_DW.DimCliente(
 ClienteKey int IDENTITY(1,1) NOT NULL PRIMARY KEY,
 ClienteID int NOT NULL UNIQUE, Nombre nvarchar(100) NOT NULL, Segmento nvarchar(50) NOT NULL
);
IF OBJECT_ID(N'GlobalTech_DW.DimSucursal',N'U') IS NULL
CREATE TABLE GlobalTech_DW.DimSucursal(
 SucursalKey int IDENTITY(1,1) NOT NULL PRIMARY KEY,
 SucursalID int NOT NULL UNIQUE, Nombre nvarchar(100) NOT NULL, Region nvarchar(50) NOT NULL
);
IF OBJECT_ID(N'GlobalTech_DW.DimVendedor',N'U') IS NULL
CREATE TABLE GlobalTech_DW.DimVendedor(
 VendedorKey int IDENTITY(1,1) NOT NULL PRIMARY KEY,
 VendedorID int NOT NULL UNIQUE, Nombre nvarchar(100) NOT NULL, Equipo nvarchar(50) NOT NULL
);
IF OBJECT_ID(N'GlobalTech_DW.FactVentas',N'U') IS NULL
CREATE TABLE GlobalTech_DW.FactVentas(
 VentaKey bigint IDENTITY(1,1) NOT NULL PRIMARY KEY CLUSTERED,
 SourceRowId bigint NOT NULL UNIQUE,
 PedidoID bigint NOT NULL, Linea int NOT NULL,
 FechaKey int NOT NULL REFERENCES GlobalTech_DW.DimFecha(FechaKey),
 ProductoKey int NOT NULL REFERENCES GlobalTech_DW.DimProducto(ProductoKey),
 ClienteKey int NOT NULL REFERENCES GlobalTech_DW.DimCliente(ClienteKey),
 SucursalKey int NOT NULL REFERENCES GlobalTech_DW.DimSucursal(SucursalKey),
 VendedorKey int NOT NULL REFERENCES GlobalTech_DW.DimVendedor(VendedorKey),
 Cantidad int NOT NULL CHECK(Cantidad BETWEEN 1 AND 10000),
 PrecioUnitario decimal(12,2) NOT NULL CHECK(PrecioUnitario>0),
 CostoUnitario decimal(12,2) NOT NULL CHECK(CostoUnitario>=0),
 IngresoTotal AS CONVERT(decimal(19,2),Cantidad*PrecioUnitario) PERSISTED,
 CostoTotal AS CONVERT(decimal(19,2),Cantidad*CostoUnitario) PERSISTED,
 Margen AS CONVERT(decimal(19,2),Cantidad*(PrecioUnitario-CostoUnitario)) PERSISTED,
 CargadoUTC datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
 CONSTRAINT UQ_FactVentas_PedidoLinea UNIQUE(PedidoID,Linea),
 CONSTRAINT CK_FactVentas_PedidoLinea CHECK(PedidoID>0 AND Linea>0)
);
GO
IF OBJECT_ID(N'GlobalTech_ETL.Control',N'U') IS NULL
CREATE TABLE GlobalTech_ETL.Control(
 Proceso sysname NOT NULL PRIMARY KEY, UltimoSourceRowId bigint NOT NULL CHECK(UltimoSourceRowId>=0)
);
IF NOT EXISTS(SELECT 1 FROM GlobalTech_ETL.Control WHERE Proceso=N'Ventas')
 INSERT GlobalTech_ETL.Control VALUES(N'Ventas',0);
IF OBJECT_ID(N'GlobalTech_ETL.Lote',N'U') IS NULL
CREATE TABLE GlobalTech_ETL.Lote(
 LoteID bigint IDENTITY PRIMARY KEY, InicioUTC datetime2(3) NOT NULL, FinUTC datetime2(3) NOT NULL,
 DesdeExclusivo bigint NULL, HastaInclusivo bigint NULL,
 Leidas bigint NULL, Cargadas bigint NULL, Rechazadas bigint NULL, Excluidas bigint NULL,
 Estado varchar(15) NOT NULL CHECK(Estado IN('OK','ERROR')), Mensaje nvarchar(4000) NULL
);
IF OBJECT_ID(N'GlobalTech_ETL.Incidencia',N'U') IS NULL
CREATE TABLE GlobalTech_ETL.Incidencia(
 SourceRowId bigint NOT NULL PRIMARY KEY REFERENCES GlobalTech_STG.VentaRaw(SourceRowId),
 LoteID bigint NOT NULL REFERENCES GlobalTech_ETL.Lote(LoteID),
 Tipo varchar(12) NOT NULL CHECK(Tipo IN('RECHAZADA','EXCLUIDA')),
 Motivo varchar(40) NOT NULL
);
GO
---## generacion de datos ######################
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
CREATE OR ALTER PROCEDURE GlobalTech_STG.usp_GenerarFuente
 @HastaFilas bigint=10000, @TamLote int=50000
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @HastaFilas IS NULL OR @TamLote IS NULL OR @HastaFilas NOT BETWEEN 1 AND 5000000 OR @TamLote NOT BETWEEN 1 AND 100000
  THROW 50001,N'Objetivo 1..5000000; lote 1..100000.',1;
 IF @@TRANCOUNT<>0 THROW 50026,N'No ejecutar dentro de una transacción externa.',1;
 DECLARE @lock int,@base bigint,@cantidad int;
 BEGIN TRY
  BEGIN TRAN;
  EXEC @lock=sys.sp_getapplock @Resource=N'GlobalTech_SalesAnalytics_Carga',@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=60000;
  IF @lock<0 THROW 50002,N'No se obtuvo bloqueo de carga.',1;
  INSERT GlobalTech_STG.Producto SELECT N, CONCAT(N'Producto ',N),
   CASE WHEN N%131=0 THEN NULL ELSE CHOOSE(1+(N-1)%10,N' Tecnología ',N'Hogar',N'Electrodomésticos',N'Accesorios',N'Oficina',N'Deportes',N'Belleza',N'Moda',N'Juguetes',N'Automotriz') END,
   CONCAT(N'Marca ',1+N%20), CONVERT(decimal(12,2),5+N%100*2.15)
  FROM GlobalTech_STG.Numero n WHERE N<=500 AND NOT EXISTS(SELECT 1 FROM GlobalTech_STG.Producto p WHERE p.ProductoID=n.N);
  INSERT GlobalTech_STG.Cliente SELECT N,CONCAT(N'Cliente ',N),
   CASE WHEN N%137=0 THEN N'  ' ELSE CHOOSE(1+N%3,N'Individual',N'Empresa',N'Premium') END
  FROM GlobalTech_STG.Numero n WHERE N<=10000 AND NOT EXISTS(SELECT 1 FROM GlobalTech_STG.Cliente c WHERE c.ClienteID=n.N);
  INSERT GlobalTech_STG.Vendedor SELECT N,CONCAT(N'Vendedor ',N),CONCAT(N'Equipo ',1+N%5)
  FROM GlobalTech_STG.Numero n WHERE N<=100 AND NOT EXISTS(SELECT 1 FROM GlobalTech_STG.Vendedor v WHERE v.VendedorID=n.N);
  INSERT GlobalTech_STG.Sucursal SELECT id,nombre,region
  FROM (VALUES (1,N'San Salvador',N'Central'),(2,N'La Libertad',N'Central'),(3,N'Chalatenango',N'Central'),
   (4,N'Santa Ana',N'Occidental'),(5,N'Ahuachapán',N'Occidental'),(6,N'Sonsonate',N'Occidental'),
   (7,N'Cuscatlán',N'Paracentral'),(8,N'La Paz',N'Paracentral'),(9,N'San Vicente',N'Paracentral'),
   (10,N'Cabañas',N'Paracentral'),(11,N'Usulután',N'Oriental'),(12,N'San Miguel',N'Oriental'),
   (13,N'Morazán',N'Oriental'),(14,N'La Unión',N'Oriental')) s(id,nombre,region)
  WHERE NOT EXISTS(SELECT 1 FROM GlobalTech_STG.Sucursal t WHERE t.SucursalID=s.id);
  COMMIT;
  WHILE 1=1
  BEGIN
   BEGIN TRAN;
   EXEC @lock=sys.sp_getapplock @Resource=N'GlobalTech_SalesAnalytics_Carga',@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=60000;
   IF @lock<0 THROW 50003,N'No se obtuvo bloqueo de carga.',1;
   SELECT @base=ISNULL(MAX(SourceRowId),0) FROM GlobalTech_STG.VentaRaw;
   IF @base>=@HastaFilas BEGIN COMMIT; BREAK; END;
   SET @cantidad=CONVERT(int,IIF(@HastaFilas-@base<@TamLote,@HastaFilas-@base,@TamLote));
   INSERT GlobalTech_STG.VentaRaw(SourceRowId,PedidoID,Linea,FechaTexto,ProductoID,ClienteID,SucursalID,VendedorID,CantidadTexto,PrecioTexto,CostoTexto,Estado)
   SELECT r.id,o.PedidoID,CONVERT(int,(b.NaturalId-1)%3+1),
    CASE WHEN r.id%503=0 THEN 'fecha mala' ELSE CONVERT(char(10),DATEADD(day,CONVERT(int,h.Fecha%1096),CONVERT(date,'20230101')),23) END,
    CASE WHEN r.id%509=0 THEN 999999 ELSE p.ProductoID END,
    CASE WHEN r.id%113=0 THEN NULL ELSE CONVERT(int,1+h.Cliente%10000) END,
    CONVERT(int,1+h.Sucursal%14),
    CASE WHEN r.id%127=0 THEN NULL ELSE CONVERT(int,1+h.Vendedor%100) END,
    CASE WHEN r.id%401=0 THEN NULL WHEN r.id%409=0 THEN '-1' ELSE CONVERT(varchar(20),1+h.Cantidad%5) END,
    CASE WHEN r.id%419=0 THEN 'N/D' ELSE CONVERT(varchar(30),CONVERT(decimal(12,2),p.CostoEstandar*(1.20+(h.Precio%70)/100.0))) END,
    CASE WHEN r.id%431=0 THEN NULL WHEN r.id%433=0 THEN '-5' ELSE CONVERT(varchar(30),p.CostoEstandar) END,
    CASE WHEN r.id%97=0 THEN ' cancelada ' WHEN r.id%89=0 THEN ' COMPLETADA ' WHEN r.id%439=0 THEN NULL ELSE 'Completada' END
   FROM GlobalTech_STG.Numero n
   CROSS APPLY(SELECT @base+CONVERT(bigint,n.N) AS id) r
   -- Duplicado deliberado: repite la clave natural de la línea anterior.
   CROSS APPLY(SELECT r.id-IIF(r.id%997=0,1,0) AS NaturalId) b
   CROSS APPLY(SELECT (b.NaturalId-1)/3+1 AS PedidoID) o
   CROSS APPLY(SELECT ABS(CONVERT(bigint,CHECKSUM(o.PedidoID,'fecha'))) Fecha,
    ABS(CONVERT(bigint,CHECKSUM(o.PedidoID,'cliente'))) Cliente,
    ABS(CONVERT(bigint,CHECKSUM(o.PedidoID,'sucursal'))) Sucursal,
    ABS(CONVERT(bigint,CHECKSUM(o.PedidoID,'vendedor'))) Vendedor,
    ABS(CONVERT(bigint,CHECKSUM(b.NaturalId,'producto'))) Producto,
    ABS(CONVERT(bigint,CHECKSUM(b.NaturalId,'cantidad'))) Cantidad,
    ABS(CONVERT(bigint,CHECKSUM(b.NaturalId,'precio'))) Precio) h
   JOIN GlobalTech_STG.Producto p ON p.ProductoID=1+h.Producto%500
   WHERE n.N<=@cantidad;
   COMMIT;
  END;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK;
  THROW;
 END CATCH;
 SELECT COUNT_BIG(*) AS FilasCrudas,MAX(SourceRowId) AS UltimoID FROM GlobalTech_STG.VentaRaw;
END;
GO
-----############ Carga SCD1, fecha, miembros desconocidos

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
CREATE OR ALTER PROCEDURE GlobalTech_ETL.usp_CargarDimensiones
AS
BEGIN
 SET NOCOUNT ON;
 IF @@TRANCOUNT=0 THROW 50004,N'Ejecutar mediante usp_CargarVentas.',1;
 -- Calendario continuo: 2023-2025. Ampliar junto con la fuente si se requiere.
 INSERT GlobalTech_DW.DimFecha(FechaKey,Fecha,Anio,Mes,Trimestre,AnioMes,InicioMes)
 SELECT CONVERT(int,CONVERT(char(8),f.Fecha,112)),f.Fecha,YEAR(f.Fecha),MONTH(f.Fecha),
  DATEPART(quarter,f.Fecha),YEAR(f.Fecha)*100+MONTH(f.Fecha),DATEFROMPARTS(YEAR(f.Fecha),MONTH(f.Fecha),1)
 FROM GlobalTech_STG.Numero n CROSS APPLY(SELECT DATEADD(day,n.N-1,CONVERT(date,'20230101')) Fecha) f
 WHERE n.N<=1096 AND NOT EXISTS(SELECT 1 FROM GlobalTech_DW.DimFecha d WHERE d.Fecha=f.Fecha);
 -- Miembros desconocidos: se conservan ingresos cuando faltan datos opcionales.
 IF NOT EXISTS (SELECT 1 FROM GlobalTech_DW.DimCliente WHERE ClienteID=0)
  INSERT GlobalTech_DW.DimCliente(ClienteID,Nombre,Segmento) VALUES(0,N'Desconocido',N'Sin segmento');
 IF NOT EXISTS (SELECT 1 FROM GlobalTech_DW.DimVendedor WHERE VendedorID=0)
  INSERT GlobalTech_DW.DimVendedor(VendedorID,Nombre,Equipo) VALUES(0,N'Desconocido',N'Sin equipo');
 -- Producto: actualización SCD1 e inserción de nuevas claves naturales.
 UPDATE d SET Nombre=COALESCE(NULLIF(LTRIM(RTRIM(s.Nombre)),N''),N'Sin nombre'), Categoria=COALESCE(NULLIF(LTRIM(RTRIM(s.Categoria)),N''),N'Sin categoría'), Marca=COALESCE(NULLIF(LTRIM(RTRIM(s.Marca)),N''),N'Sin marca')
 FROM GlobalTech_DW.DimProducto d JOIN GlobalTech_STG.Producto s ON s.ProductoID=d.ProductoID WHERE s.ProductoID>0
 AND EXISTS(SELECT d.Nombre,d.Categoria,d.Marca EXCEPT SELECT COALESCE(NULLIF(LTRIM(RTRIM(s.Nombre)),N''),N'Sin nombre'),COALESCE(NULLIF(LTRIM(RTRIM(s.Categoria)),N''),N'Sin categoría'),COALESCE(NULLIF(LTRIM(RTRIM(s.Marca)),N''),N'Sin marca'));
 INSERT GlobalTech_DW.DimProducto(ProductoID,Nombre,Categoria,Marca)
 SELECT s.ProductoID,COALESCE(NULLIF(LTRIM(RTRIM(s.Nombre)),N''),N'Sin nombre'),COALESCE(NULLIF(LTRIM(RTRIM(s.Categoria)),N''),N'Sin categoría'),COALESCE(NULLIF(LTRIM(RTRIM(s.Marca)),N''),N'Sin marca')
 FROM GlobalTech_STG.Producto s WHERE s.ProductoID>0 AND NOT EXISTS(SELECT 1 FROM GlobalTech_DW.DimProducto d WHERE d.ProductoID=s.ProductoID);
 -- Cliente: actualización SCD1 e inserción de nuevas claves naturales.
 UPDATE d SET Nombre=COALESCE(NULLIF(LTRIM(RTRIM(s.Nombre)),N''),N'Sin nombre'), Segmento=COALESCE(NULLIF(LTRIM(RTRIM(s.Segmento)),N''),N'Sin segmento')
 FROM GlobalTech_DW.DimCliente d JOIN GlobalTech_STG.Cliente s ON s.ClienteID=d.ClienteID WHERE s.ClienteID>0
 AND EXISTS(SELECT d.Nombre,d.Segmento EXCEPT SELECT COALESCE(NULLIF(LTRIM(RTRIM(s.Nombre)),N''),N'Sin nombre'),COALESCE(NULLIF(LTRIM(RTRIM(s.Segmento)),N''),N'Sin segmento'));
 INSERT GlobalTech_DW.DimCliente(ClienteID,Nombre,Segmento)
 SELECT s.ClienteID,COALESCE(NULLIF(LTRIM(RTRIM(s.Nombre)),N''),N'Sin nombre'),COALESCE(NULLIF(LTRIM(RTRIM(s.Segmento)),N''),N'Sin segmento')
 FROM GlobalTech_STG.Cliente s WHERE s.ClienteID>0 AND NOT EXISTS(SELECT 1 FROM GlobalTech_DW.DimCliente d WHERE d.ClienteID=s.ClienteID);
 -- Sucursal: actualización SCD1 e inserción de nuevas claves naturales.
 UPDATE d SET Nombre=COALESCE(NULLIF(LTRIM(RTRIM(s.Nombre)),N''),N'Sin nombre'), Region=COALESCE(NULLIF(LTRIM(RTRIM(s.Region)),N''),N'Sin región')
 FROM GlobalTech_DW.DimSucursal d JOIN GlobalTech_STG.Sucursal s ON s.SucursalID=d.SucursalID WHERE s.SucursalID>0
 AND EXISTS(SELECT d.Nombre,d.Region EXCEPT SELECT COALESCE(NULLIF(LTRIM(RTRIM(s.Nombre)),N''),N'Sin nombre'),COALESCE(NULLIF(LTRIM(RTRIM(s.Region)),N''),N'Sin región'));
 INSERT GlobalTech_DW.DimSucursal(SucursalID,Nombre,Region)
 SELECT s.SucursalID,COALESCE(NULLIF(LTRIM(RTRIM(s.Nombre)),N''),N'Sin nombre'),COALESCE(NULLIF(LTRIM(RTRIM(s.Region)),N''),N'Sin región')
 FROM GlobalTech_STG.Sucursal s WHERE s.SucursalID>0 AND NOT EXISTS(SELECT 1 FROM GlobalTech_DW.DimSucursal d WHERE d.SucursalID=s.SucursalID);
 -- Vendedor: actualización SCD1 e inserción de nuevas claves naturales.
 UPDATE d SET Nombre=COALESCE(NULLIF(LTRIM(RTRIM(s.Nombre)),N''),N'Sin nombre'), Equipo=COALESCE(NULLIF(LTRIM(RTRIM(s.Equipo)),N''),N'Sin equipo')
 FROM GlobalTech_DW.DimVendedor d JOIN GlobalTech_STG.Vendedor s ON s.VendedorID=d.VendedorID WHERE s.VendedorID>0
 AND EXISTS(SELECT d.Nombre,d.Equipo EXCEPT SELECT COALESCE(NULLIF(LTRIM(RTRIM(s.Nombre)),N''),N'Sin nombre'),COALESCE(NULLIF(LTRIM(RTRIM(s.Equipo)),N''),N'Sin equipo'));
 INSERT GlobalTech_DW.DimVendedor(VendedorID,Nombre,Equipo)
 SELECT s.VendedorID,COALESCE(NULLIF(LTRIM(RTRIM(s.Nombre)),N''),N'Sin nombre'),COALESCE(NULLIF(LTRIM(RTRIM(s.Equipo)),N''),N'Sin equipo')
 FROM GlobalTech_STG.Vendedor s WHERE s.VendedorID>0 AND NOT EXISTS(SELECT 1 FROM GlobalTech_DW.DimVendedor d WHERE d.VendedorID=s.VendedorID);
END;
GO

----#####  Extracción, transformación y carga en lotes
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
CREATE OR ALTER PROCEDURE GlobalTech_ETL.usp_CargarVentas @TamLote int=50000
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @TamLote IS NULL OR @TamLote NOT BETWEEN 1 AND 100000 THROW 50005,N'Lote inválido.',1;
 IF @@TRANCOUNT<>0 THROW 50006,N'No ejecutar dentro de una transacción externa.',1;
 DECLARE @desde bigint,@hasta bigint,@tope bigint,@lote bigint,@lock int,
  @leidas bigint,@cargadas bigint,@rechazadas bigint,@excluidas bigint,
  @inicio datetime2(3),@msg nvarchar(4000),@cliente0 int,@vendedor0 int;
 -- Captura corte del origen. No persigue indefinidamente nuevos ingresos.
 SELECT @tope=ISNULL(MAX(SourceRowId),0) FROM GlobalTech_STG.VentaRaw;
 WHILE 1=1
 BEGIN
  SELECT @desde=NULL,@hasta=NULL,@inicio=SYSUTCDATETIME();
  BEGIN TRY
   BEGIN TRAN;
   EXEC @lock=sys.sp_getapplock @Resource=N'GlobalTech_SalesAnalytics_Carga',@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=60000;
   IF @lock<0 THROW 50007,N'No se obtuvo bloqueo de ETL.',1;
   SELECT @desde=UltimoSourceRowId FROM GlobalTech_ETL.Control WITH(UPDLOCK,HOLDLOCK) WHERE Proceso=N'Ventas';
   IF @desde IS NULL THROW 50008,N'Falta registro de control.',1;
   IF @desde>=@tope BEGIN COMMIT; BREAK; END;
   EXEC GlobalTech_ETL.usp_CargarDimensiones;
   SELECT @cliente0=ClienteKey FROM GlobalTech_DW.DimCliente WHERE ClienteID=0;
   SELECT @vendedor0=VendedorKey FROM GlobalTech_DW.DimVendedor WHERE VendedorID=0;
   -- EXTRACT: ventana ordenada de filas no procesadas.
   SELECT TOP (@TamLote) * INTO #Raw
   FROM GlobalTech_STG.VentaRaw WHERE SourceRowId>@desde AND SourceRowId<=@tope ORDER BY SourceRowId;
   SELECT @hasta=MAX(SourceRowId),@leidas=COUNT_BIG(*) FROM #Raw;
   IF @leidas=0 THROW 50009,N'Watermark inconsistente con staging.',1;
   -- TRANSFORM: TRY_CONVERT evita que un formato inválido interrumpa el lote.
   -- Solo costo NULL/vacío usa costo estándar; costo ilegible o negativo se rechaza.
   SELECT r.SourceRowId,r.PedidoID,r.Linea,d.FechaKey,p.ProductoKey,
    ISNULL(c.ClienteKey,@cliente0) ClienteKey,s.SucursalKey,ISNULL(v.VendedorKey,@vendedor0) VendedorKey,
    x.Cantidad,x.Precio,COALESCE(x.Costo,IIF(z.CostoTexto IS NULL,sp.CostoEstandar,NULL)) Costo,
    CONVERT(varchar(40),CASE
     WHEN x.Estado='CANCELADA' THEN 'CANCELADA'
     WHEN x.Estado IS NULL OR x.Estado<>'COMPLETADA' THEN 'ESTADO_NO_VALIDO'
     WHEN r.PedidoID<=0 OR r.Linea<=0 THEN 'CLAVE_NO_VALIDA'
     WHEN d.FechaKey IS NULL THEN 'FECHA_NO_VALIDA'
     WHEN p.ProductoKey IS NULL THEN 'PRODUCTO_NO_VALIDO'
     WHEN s.SucursalKey IS NULL THEN 'SUCURSAL_NO_VALIDA'
     WHEN x.Cantidad IS NULL OR x.Cantidad NOT BETWEEN 1 AND 10000 THEN 'CANTIDAD_NO_VALIDA'
     WHEN x.Precio IS NULL OR x.Precio<=0 THEN 'PRECIO_NO_VALIDO'
     WHEN z.CostoTexto IS NOT NULL AND (x.Costo IS NULL OR x.Costo<0) THEN 'COSTO_NO_VALIDO'
     WHEN z.CostoTexto IS NULL AND (sp.CostoEstandar IS NULL OR sp.CostoEstandar<0) THEN 'COSTO_ESTANDAR_NO_VALIDO'
     ELSE NULL END) Motivo
   INTO #T
   FROM #Raw r
   CROSS APPLY(SELECT NULLIF(LTRIM(RTRIM(r.CostoTexto)),'') CostoTexto) z
   CROSS APPLY(SELECT TRY_CONVERT(date,NULLIF(LTRIM(RTRIM(r.FechaTexto)),''),23) Fecha,
    TRY_CONVERT(int,NULLIF(LTRIM(RTRIM(r.CantidadTexto)),'')) Cantidad,
    TRY_CONVERT(decimal(12,2),NULLIF(LTRIM(RTRIM(r.PrecioTexto)),'')) Precio,
    TRY_CONVERT(decimal(12,2),z.CostoTexto) Costo,
    UPPER(NULLIF(LTRIM(RTRIM(r.Estado)),'')) Estado) x
   LEFT JOIN GlobalTech_DW.DimFecha d ON d.Fecha=x.Fecha
   LEFT JOIN GlobalTech_STG.Producto sp ON sp.ProductoID=r.ProductoID AND sp.ProductoID>0
   LEFT JOIN GlobalTech_DW.DimProducto p ON p.ProductoID=sp.ProductoID
   LEFT JOIN GlobalTech_DW.DimSucursal s ON s.SucursalID=r.SucursalID AND s.SucursalID>0
   LEFT JOIN GlobalTech_DW.DimCliente c ON c.ClienteID=r.ClienteID
   LEFT JOIN GlobalTech_DW.DimVendedor v ON v.VendedorID=r.VendedorID;
   -- Duplicados históricos y dentro del lote. Conservar primera fila válida.
   UPDATE t SET Motivo='DUPLICADO' FROM #T t
   WHERE t.Motivo IS NULL AND EXISTS(SELECT 1 FROM GlobalTech_DW.FactVentas f WHERE f.PedidoID=t.PedidoID AND f.Linea=t.Linea);
   ;WITH R AS(
    SELECT SourceRowId,Motivo,ROW_NUMBER() OVER(PARTITION BY PedidoID,Linea ORDER BY SourceRowId) rn
    FROM #T WHERE Motivo IS NULL
   )
   UPDATE t SET Motivo='DUPLICADO' FROM #T t JOIN R ON R.SourceRowId=t.SourceRowId WHERE R.rn>1;
   -- LOAD: métricas persistentes calculadas al insertar.
   INSERT GlobalTech_DW.FactVentas(SourceRowId,PedidoID,Linea,FechaKey,ProductoKey,ClienteKey,SucursalKey,VendedorKey,Cantidad,PrecioUnitario,CostoUnitario)
   SELECT SourceRowId,PedidoID,Linea,FechaKey,ProductoKey,ClienteKey,SucursalKey,VendedorKey,Cantidad,Precio,Costo
   FROM #T WHERE Motivo IS NULL;
   SET @cargadas=@@ROWCOUNT;
   SELECT @rechazadas=COUNT_BIG(CASE WHEN Motivo IS NOT NULL AND Motivo<>'CANCELADA' THEN 1 END),
    @excluidas=COUNT_BIG(CASE WHEN Motivo='CANCELADA' THEN 1 END) FROM #T;
   IF @leidas<>@cargadas+@rechazadas+@excluidas THROW 50010,N'Desbalance de lote.',1;
   INSERT GlobalTech_ETL.Lote(InicioUTC,FinUTC,DesdeExclusivo,HastaInclusivo,Leidas,Cargadas,Rechazadas,Excluidas,Estado)
   VALUES(@inicio,SYSUTCDATETIME(),@desde,@hasta,@leidas,@cargadas,@rechazadas,@excluidas,'OK');
   SET @lote=CONVERT(bigint,SCOPE_IDENTITY());
   INSERT GlobalTech_ETL.Incidencia(SourceRowId,LoteID,Tipo,Motivo)
   SELECT SourceRowId,@lote,IIF(Motivo='CANCELADA','EXCLUIDA','RECHAZADA'),Motivo FROM #T WHERE Motivo IS NOT NULL;
   UPDATE GlobalTech_ETL.Control SET UltimoSourceRowId=@hasta WHERE Proceso=N'Ventas';
   DROP TABLE #T; DROP TABLE #Raw;
   COMMIT;
  END TRY
  BEGIN CATCH
   SET @msg=ERROR_MESSAGE();
   IF XACT_STATE()<>0 ROLLBACK;
   INSERT GlobalTech_ETL.Lote(InicioUTC,FinUTC,DesdeExclusivo,HastaInclusivo,Estado,Mensaje)
   VALUES(@inicio,SYSUTCDATETIME(),@desde,@hasta,'ERROR',@msg);
   THROW;
  END CATCH;
 END;
 SELECT UltimoSourceRowId FROM GlobalTech_ETL.Control WHERE Proceso=N'Ventas';
 SELECT Estado,COUNT_BIG(*) Lotes,SUM(Leidas) Leidas,SUM(Cargadas) Cargadas,
  SUM(Rechazadas) Rechazadas,SUM(Excluidas) Excluidas FROM GlobalTech_ETL.Lote GROUP BY Estado;
END;
GO

 
----#####  Genera 10.000 filas y prueba reejecución

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
EXEC GlobalTech_STG.usp_GenerarFuente @HastaFilas=10000,@TamLote=50000;
EXEC GlobalTech_ETL.usp_CargarVentas @TamLote=50000;
GO
-- Demostración de idempotencia: segunda ejecución no carga hechos nuevos.
DECLARE @antes bigint=(SELECT COUNT_BIG(*) FROM GlobalTech_DW.FactVentas);
EXEC GlobalTech_ETL.usp_CargarVentas @TamLote=50000;
IF @antes<>(SELECT COUNT_BIG(*) FROM GlobalTech_DW.FactVentas)
 THROW 50011,N'Falló prueba de idempotencia.',1;
SELECT @antes AS HechosAntes,COUNT_BIG(*) AS HechosDespues FROM GlobalTech_DW.FactVentas;
GO
----Prueba repetible de aumento 10.000 -> 20.000.
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
DECLARE @wmAntes bigint=(SELECT UltimoSourceRowId FROM GlobalTech_ETL.Control WHERE Proceso=N'Ventas'),
 @crudasAntes bigint=(SELECT COUNT_BIG(*) FROM GlobalTech_STG.VentaRaw),
 @hechosAntes bigint=(SELECT COUNT_BIG(*) FROM GlobalTech_DW.FactVentas),
 @incAntes bigint=(SELECT COUNT_BIG(*) FROM GlobalTech_ETL.Incidencia);
IF @crudasAntes>20000 THROW 50027,N'Prueba diseñada para un origen de hasta 20.000 filas.',1;
IF @wmAntes<>(SELECT ISNULL(MAX(SourceRowId),0) FROM GlobalTech_STG.VentaRaw)
 THROW 50028,N'Primero procese todos los datos pendientes.',1;
EXEC GlobalTech_STG.usp_GenerarFuente @HastaFilas=20000,@TamLote=50000;
EXEC GlobalTech_ETL.usp_CargarVentas @TamLote=50000;
DECLARE @hechosDespues bigint=(SELECT COUNT_BIG(*) FROM GlobalTech_DW.FactVentas),
 @incDespues bigint=(SELECT COUNT_BIG(*) FROM GlobalTech_ETL.Incidencia),
 @wmDespues bigint=(SELECT UltimoSourceRowId FROM GlobalTech_ETL.Control WHERE Proceso=N'Ventas');
IF @wmDespues<>20000 OR (SELECT COUNT_BIG(*) FROM GlobalTech_STG.VentaRaw)<>20000
 THROW 50029,N'No se alcanzó el objetivo de fuente.',1;
IF 20000-@crudasAntes<>@hechosDespues-@hechosAntes+@incDespues-@incAntes
 THROW 50030,N'Desbalance del tramo incremental.',1;
EXEC GlobalTech_ETL.usp_CargarVentas @TamLote=50000;
IF @hechosDespues<>(SELECT COUNT_BIG(*) FROM GlobalTech_DW.FactVentas) OR @incDespues<>(SELECT COUNT_BIG(*) FROM GlobalTech_ETL.Incidencia)
 THROW 50031,N'La reejecución no fue idempotente.',1;
SELECT @wmAntes WatermarkAntes,@wmDespues WatermarkDespues,
 @hechosDespues-@hechosAntes NuevosHechos,@incDespues-@incAntes NuevasIncidencias,
 N'OK: prueba incremental e idempotencia' Resultado;
GO

----###Reconciliación, integridad y calidad 
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
DECLARE @wm bigint=(SELECT UltimoSourceRowId FROM GlobalTech_ETL.Control WHERE Proceso=N'Ventas');
SELECT @wm Watermark,(SELECT COUNT_BIG(*) FROM GlobalTech_STG.VentaRaw) Crudas,
 (SELECT COUNT_BIG(*) FROM GlobalTech_STG.VentaRaw WHERE SourceRowId>@wm) Pendientes,
 (SELECT COUNT_BIG(*) FROM GlobalTech_DW.FactVentas) Hechos,
 (SELECT COUNT_BIG(*) FROM GlobalTech_ETL.Incidencia WHERE Tipo='RECHAZADA') Rechazadas,
 (SELECT COUNT_BIG(*) FROM GlobalTech_ETL.Incidencia WHERE Tipo='EXCLUIDA') Excluidas;
SELECT 'Fecha' Dimension,COUNT_BIG(*) Registros FROM GlobalTech_DW.DimFecha
UNION ALL SELECT 'Producto',COUNT_BIG(*) FROM GlobalTech_DW.DimProducto
UNION ALL SELECT 'Cliente',COUNT_BIG(*) FROM GlobalTech_DW.DimCliente
UNION ALL SELECT 'Sucursal',COUNT_BIG(*) FROM GlobalTech_DW.DimSucursal
UNION ALL SELECT 'Vendedor',COUNT_BIG(*) FROM GlobalTech_DW.DimVendedor;
SELECT Tipo,Motivo,COUNT_BIG(*) Filas FROM GlobalTech_ETL.Incidencia GROUP BY Tipo,Motivo ORDER BY Tipo,Filas DESC;
SELECT TOP (100) i.Tipo,i.Motivo,r.* FROM GlobalTech_ETL.Incidencia i JOIN GlobalTech_STG.VentaRaw r ON r.SourceRowId=i.SourceRowId ORDER BY i.SourceRowId;
SELECT TOP (100) * FROM GlobalTech_ETL.Lote ORDER BY LoteID DESC;
IF EXISTS(SELECT 1 FROM GlobalTech_ETL.Lote WHERE Estado='OK' AND Leidas<>Cargadas+Rechazadas+Excluidas)
 THROW 50012,N'Desbalance de auditoría.',1;
IF (SELECT COUNT_BIG(*) FROM GlobalTech_STG.VentaRaw WHERE SourceRowId<=@wm)
 <> (SELECT COUNT_BIG(*) FROM GlobalTech_DW.FactVentas)+(SELECT COUNT_BIG(*) FROM GlobalTech_ETL.Incidencia)
 THROW 50013,N'Desbalance de staging y Data Mart.',1;
IF EXISTS(
 SELECT 1 FROM GlobalTech_STG.VentaRaw r LEFT JOIN GlobalTech_DW.FactVentas f ON f.SourceRowId=r.SourceRowId
 LEFT JOIN GlobalTech_ETL.Incidencia i ON i.SourceRowId=r.SourceRowId
 WHERE r.SourceRowId<=@wm AND ((f.SourceRowId IS NULL AND i.SourceRowId IS NULL)
 OR (f.SourceRowId IS NOT NULL AND i.SourceRowId IS NOT NULL))
) THROW 50014,N'Fila procesada sin destino único.',1;
IF EXISTS(SELECT 1 FROM GlobalTech_DW.FactVentas f LEFT JOIN GlobalTech_STG.VentaRaw r ON f.SourceRowId=r.SourceRowId
 WHERE r.SourceRowId IS NULL OR f.SourceRowId>@wm)
 THROW 50015,N'Hecho sin origen procesado.',1;
IF EXISTS(SELECT 1 FROM GlobalTech_DW.FactVentas WHERE Margen<>IngresoTotal-CostoTotal)
 THROW 50016,N'Margen inconsistente.',1;
IF EXISTS(SELECT 1 FROM GlobalTech_DW.FactVentas GROUP BY PedidoID,Linea HAVING COUNT_BIG(*)>1)
 THROW 50017,N'Clave de negocio duplicada.',1;
IF EXISTS(SELECT 1 FROM GlobalTech_DW.FactVentas f
 LEFT JOIN GlobalTech_DW.DimFecha d ON d.FechaKey=f.FechaKey LEFT JOIN GlobalTech_DW.DimProducto p ON p.ProductoKey=f.ProductoKey
 LEFT JOIN GlobalTech_DW.DimCliente c ON c.ClienteKey=f.ClienteKey LEFT JOIN GlobalTech_DW.DimSucursal s ON s.SucursalKey=f.SucursalKey
 LEFT JOIN GlobalTech_DW.DimVendedor v ON v.VendedorKey=f.VendedorKey
 WHERE d.FechaKey IS NULL OR p.ProductoKey IS NULL OR c.ClienteKey IS NULL OR s.SucursalKey IS NULL OR v.VendedorKey IS NULL)
 THROW 50018,N'Hechos huérfanos.',1;
SELECT COUNT_BIG(*) Hechos,COUNT_BIG(DISTINCT PedidoID) Pedidos,
 SUM(IngresoTotal) Ingresos,SUM(CostoTotal) Costos,SUM(Margen) Margen,
 SUM(CONVERT(bigint,Cantidad)) Unidades,
 SUM(CONVERT(bigint,CASE WHEN c.ClienteID=0 THEN 1 ELSE 0 END)) ClienteDesconocido,
 SUM(CONVERT(bigint,CASE WHEN v.VendedorID=0 THEN 1 ELSE 0 END)) VendedorDesconocido
FROM GlobalTech_DW.FactVentas f JOIN GlobalTech_DW.DimCliente c ON c.ClienteKey=f.ClienteKey JOIN GlobalTech_DW.DimVendedor v ON v.VendedorKey=f.VendedorKey;
SELECT N'OK: controles de integridad superados' Resultado;
GO



----##Define y mide consultas sin índices analíticos

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
CREATE OR ALTER PROCEDURE GlobalTech_BI.usp_Benchmark
AS
BEGIN
 SET NOCOUNT ON;
 -- Q1: consulta selectiva de un producto y un mes.
 SELECT f.FechaKey,SUM(f.IngresoTotal) Ingresos,SUM(f.Margen) Margen,
  SUM(CONVERT(bigint,f.Cantidad)) Unidades
 FROM GlobalTech_DW.FactVentas f JOIN GlobalTech_DW.DimProducto p ON p.ProductoKey=f.ProductoKey
 WHERE p.ProductoID=25 AND f.FechaKey>=20250601 AND f.FechaKey<20250701
 GROUP BY f.FechaKey ORDER BY f.FechaKey OPTION(RECOMPILE);
 -- Q2: agregación mensual por sucursal en un trimestre.
 SELECT f.FechaKey/100 AnioMes,s.Nombre Sucursal,SUM(f.IngresoTotal) Ingresos,
  SUM(f.Margen) Margen,SUM(CONVERT(bigint,f.Cantidad)) Unidades
 FROM GlobalTech_DW.FactVentas f JOIN GlobalTech_DW.DimSucursal s ON s.SucursalKey=f.SucursalKey
 WHERE f.FechaKey>=20250401 AND f.FechaKey<20250701
 GROUP BY f.FechaKey/100,s.Nombre ORDER BY AnioMes,Sucursal OPTION(RECOMPILE);
END;
GO
IF EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'GlobalTech_DW.FactVentas')
 AND name IN(N'IX_FactVentas_Producto_Fecha',N'IX_FactVentas_Fecha_Sucursal'))
 THROW 50019,N'Ya existen índices analíticos. Ejecutar 09b si desea repetir línea base.',1;
IF NOT EXISTS(SELECT 1 FROM GlobalTech_DW.FactVentas)
 THROW 50020,N'Primero cargue datos.',1;
SELECT 'ANTES' Escenario,COUNT_BIG(*) Filas,MIN(FechaKey) FechaMin,MAX(FechaKey) FechaMax FROM GlobalTech_DW.FactVentas;
-- Calentamiento (no registrar sus tiempos).
EXEC GlobalTech_BI.usp_Benchmark;
-- Tres repeticiones medidas. Guardar los resultados y mensajes de cada una.
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
PRINT 'ANTES - repetición 1'; EXEC GlobalTech_BI.usp_Benchmark;
PRINT 'ANTES - repetición 2'; EXEC GlobalTech_BI.usp_Benchmark;
PRINT 'ANTES - repetición 3'; EXEC GlobalTech_BI.usp_Benchmark;
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
GO
----### validacion quitando los indices
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
DROP INDEX IF EXISTS IX_FactVentas_Producto_Fecha ON GlobalTech_DW.FactVentas;
DROP INDEX IF EXISTS IX_FactVentas_Fecha_Sucursal ON GlobalTech_DW.FactVentas;
GO


---####Crea índices analíticos de cobertura
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'GlobalTech_DW.FactVentas') AND name=N'IX_FactVentas_Producto_Fecha')
 CREATE NONCLUSTERED INDEX IX_FactVentas_Producto_Fecha
 ON GlobalTech_DW.FactVentas(ProductoKey,FechaKey) INCLUDE(IngresoTotal,Margen,Cantidad);
IF NOT EXISTS(SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID(N'GlobalTech_DW.FactVentas') AND name=N'IX_FactVentas_Fecha_Sucursal')
 CREATE NONCLUSTERED INDEX IX_FactVentas_Fecha_Sucursal
 ON GlobalTech_DW.FactVentas(FechaKey,SucursalKey) INCLUDE(IngresoTotal,Margen,Cantidad);
GO
-- Inventario básico (sin permisos de DMV de rendimiento).
SELECT i.name,i.type_desc,SUM(CONVERT(bigint,p.rows)) FilasAproximadas
FROM sys.indexes i JOIN sys.partitions p ON i.object_id=p.object_id AND i.index_id=p.index_id
WHERE i.object_id=OBJECT_ID(N'GlobalTech_DW.FactVentas') GROUP BY i.name,i.type_desc ORDER BY i.name;
GO
-- Inventario opcional de tamaño. Algunos servicios administrados restringen la DMV.
-- SQL dinámico permite capturar también errores de compilación/permisos de esta consulta.
BEGIN TRY
 EXEC sys.sp_executesql N'
 SELECT i.name,i.type_desc,SUM(p.row_count) Filas,
 SUM(p.used_page_count)*8.0/1024 MBUsados
 FROM sys.indexes i JOIN sys.dm_db_partition_stats p ON i.object_id=p.object_id AND i.index_id=p.index_id
 WHERE i.object_id=OBJECT_ID(N''GlobalTech_DW.FactVentas'') GROUP BY i.name,i.type_desc ORDER BY i.name;';
END TRY
BEGIN CATCH
 PRINT N'Inventario opcional de tamaño no disponible: '+ERROR_MESSAGE();
END CATCH;
GO


----###se Repiten exactamente las mismas consultas

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
IF (SELECT COUNT(*) FROM sys.indexes WHERE object_id=OBJECT_ID(N'GlobalTech_DW.FactVentas')
 AND name IN(N'IX_FactVentas_Producto_Fecha',N'IX_FactVentas_Fecha_Sucursal'))<>2
 THROW 50021,N'Ejecutar primero 10_Indices.sql.',1;
SELECT 'DESPUES' Escenario,COUNT_BIG(*) Filas,MIN(FechaKey) FechaMin,MAX(FechaKey) FechaMax FROM GlobalTech_DW.FactVentas;
EXEC GlobalTech_BI.usp_Benchmark; -- calentamiento
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
PRINT 'DESPUES - repetición 1'; EXEC GlobalTech_BI.usp_Benchmark;
PRINT 'DESPUES - repetición 2'; EXEC GlobalTech_BI.usp_Benchmark;
PRINT 'DESPUES - repetición 3'; EXEC GlobalTech_BI.usp_Benchmark;
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
GO



----#######Vistas de detalle/KPI y tabla materializada


SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
CREATE OR ALTER VIEW GlobalTech_BI.vw_VentasDetalle
AS
SELECT f.VentaKey,f.PedidoID,f.Linea,d.Fecha,d.Anio,d.Mes,d.AnioMes,
 p.Nombre Producto,p.Categoria,p.Marca,c.Nombre Cliente,c.Segmento,s.Nombre Sucursal,s.Region,
 v.Nombre Vendedor,v.Equipo,f.Cantidad,f.PrecioUnitario,f.CostoUnitario,f.IngresoTotal,f.CostoTotal,f.Margen
FROM GlobalTech_DW.FactVentas f
JOIN GlobalTech_DW.DimFecha d ON d.FechaKey=f.FechaKey
JOIN GlobalTech_DW.DimProducto p ON p.ProductoKey=f.ProductoKey
JOIN GlobalTech_DW.DimCliente c ON c.ClienteKey=f.ClienteKey
JOIN GlobalTech_DW.DimSucursal s ON s.SucursalKey=f.SucursalKey
JOIN GlobalTech_DW.DimVendedor v ON v.VendedorKey=f.VendedorKey;
GO
CREATE OR ALTER VIEW GlobalTech_BI.vw_KPI
AS
SELECT SUM(IngresoTotal) Ingresos,SUM(Margen) Margen,
 CONVERT(decimal(19,4),SUM(Margen)/NULLIF(SUM(IngresoTotal),0)*100) RentabilidadPct,
 CONVERT(decimal(19,2),SUM(IngresoTotal)/NULLIF(COUNT_BIG(DISTINCT PedidoID),0)) TicketPromedio,
 COUNT_BIG(DISTINCT PedidoID) Pedidos,SUM(CONVERT(bigint,Cantidad)) Unidades
FROM GlobalTech_DW.FactVentas;
GO
IF OBJECT_ID(N'GlobalTech_BI.VentasMensuales',N'U') IS NULL
CREATE TABLE GlobalTech_BI.VentasMensuales(
 AnioMes int NOT NULL,SucursalKey int NOT NULL REFERENCES GlobalTech_DW.DimSucursal(SucursalKey),
 Categoria nvarchar(60) NOT NULL,Ingresos decimal(38,2) NOT NULL,Costos decimal(38,2) NOT NULL,
 Margen decimal(38,2) NOT NULL,Unidades bigint NOT NULL,Lineas bigint NOT NULL,
 Watermark bigint NOT NULL,RefrescoUTC datetime2(0) NOT NULL,
 PRIMARY KEY(AnioMes,SucursalKey,Categoria)
);
GO
CREATE OR ALTER PROCEDURE GlobalTech_BI.usp_RefrescarVentasMensuales
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @@TRANCOUNT<>0 THROW 50022,N'No ejecutar dentro de transacción externa.',1;
 DECLARE @lock int,@wm bigint,@ahora datetime2(0)=SYSUTCDATETIME();
 BEGIN TRY
  BEGIN TRAN;
  EXEC @lock=sys.sp_getapplock @Resource=N'GlobalTech_SalesAnalytics_Carga',@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=60000;
  IF @lock<0 THROW 50023,N'No se obtuvo bloqueo de refresco.',1;
  SELECT @wm=UltimoSourceRowId FROM GlobalTech_ETL.Control WHERE Proceso=N'Ventas';
  -- Reemplazo atómico de esta tabla derivada; no cambia hechos.
  DELETE FROM GlobalTech_BI.VentasMensuales;
  INSERT GlobalTech_BI.VentasMensuales
  SELECT f.FechaKey/100,f.SucursalKey,p.Categoria,SUM(f.IngresoTotal),SUM(f.CostoTotal),SUM(f.Margen),
   SUM(CONVERT(bigint,f.Cantidad)),COUNT_BIG(*),@wm,@ahora
  FROM GlobalTech_DW.FactVentas f JOIN GlobalTech_DW.DimProducto p ON p.ProductoKey=f.ProductoKey
  GROUP BY f.FechaKey/100,f.SucursalKey,p.Categoria;
  COMMIT;
 END TRY
 BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK;
  THROW;
 END CATCH;
END;
GO
EXEC GlobalTech_BI.usp_RefrescarVentasMensuales;
GO



----###CTE, LAG, YTD, ranking, conciliación y benchmark agregado

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
GO
-- Cuatro KPIs globales.
SELECT * FROM GlobalTech_BI.vw_KPI;
-- Calendario continuo, incluso meses sin ventas: LAG compara meses consecutivos.
;WITH Meses AS(SELECT DISTINCT AnioMes FROM GlobalTech_DW.DimFecha),
 VentasMes AS(SELECT FechaKey/100 AnioMes,SUM(IngresoTotal) Ingresos,SUM(Margen) Margen
 FROM GlobalTech_DW.FactVentas GROUP BY FechaKey/100),
 Serie AS(SELECT m.AnioMes,COALESCE(v.Ingresos,0) Ingresos,COALESCE(v.Margen,0) Margen
 FROM Meses m LEFT JOIN VentasMes v ON v.AnioMes=m.AnioMes),
 Comparacion AS(SELECT *,LAG(Ingresos) OVER(ORDER BY AnioMes) MesAnterior,
 SUM(Ingresos) OVER(PARTITION BY AnioMes/100 ORDER BY AnioMes ROWS UNBOUNDED PRECEDING) IngresosYTD
 FROM Serie)
SELECT *,CONVERT(decimal(19,4),(Ingresos-MesAnterior)/NULLIF(MesAnterior,0)*100) CrecimientoPct
FROM Comparacion ORDER BY AnioMes;
-- Ranking y participación por categoría.
;WITH C AS(SELECT p.Categoria,SUM(f.IngresoTotal) Ingresos,SUM(f.Margen) Margen
 FROM GlobalTech_DW.FactVentas f JOIN GlobalTech_DW.DimProducto p ON p.ProductoKey=f.ProductoKey GROUP BY p.Categoria)
SELECT *,DENSE_RANK() OVER(ORDER BY Ingresos DESC) Ranking,
 CONVERT(decimal(19,4),Ingresos/NULLIF(SUM(Ingresos) OVER(),0)*100) ParticipacionPct,
 CONVERT(decimal(19,4),Margen/NULLIF(Ingresos,0)*100) RentabilidadPct
FROM C ORDER BY Ranking,Categoria;
-- Rentabilidad y ticket por sucursal.
SELECT s.Nombre,s.Region,SUM(f.IngresoTotal) Ingresos,SUM(f.Margen) Margen,
 CONVERT(decimal(19,4),SUM(f.Margen)/NULLIF(SUM(f.IngresoTotal),0)*100) RentabilidadPct,
 CONVERT(decimal(19,2),SUM(f.IngresoTotal)/NULLIF(COUNT_BIG(DISTINCT f.PedidoID),0)) TicketPromedio
FROM GlobalTech_DW.FactVentas f JOIN GlobalTech_DW.DimSucursal s ON s.SucursalKey=f.SucursalKey
GROUP BY s.Nombre,s.Region ORDER BY Margen DESC;
GO
-- Comprobar igualdad por grano y vigencia de la tabla materializada.
DECLARE @wm bigint=(SELECT UltimoSourceRowId FROM GlobalTech_ETL.Control WHERE Proceso=N'Ventas');
IF EXISTS(SELECT 1 FROM GlobalTech_BI.VentasMensuales WHERE Watermark<>@wm)
 THROW 50024,N'Refrescar tabla materializada antes de comparar.',1;
SELECT f.FechaKey/100 AnioMes,f.SucursalKey,p.Categoria,SUM(f.IngresoTotal) Ingresos,
 SUM(f.CostoTotal) Costos,SUM(f.Margen) Margen,SUM(CONVERT(bigint,f.Cantidad)) Unidades,COUNT_BIG(*) Lineas
INTO #Detalle
FROM GlobalTech_DW.FactVentas f JOIN GlobalTech_DW.DimProducto p ON p.ProductoKey=f.ProductoKey
GROUP BY f.FechaKey/100,f.SucursalKey,p.Categoria;
IF EXISTS(SELECT * FROM #Detalle EXCEPT SELECT AnioMes,SucursalKey,Categoria,Ingresos,Costos,Margen,Unidades,Lineas FROM GlobalTech_BI.VentasMensuales)
 OR EXISTS(SELECT AnioMes,SucursalKey,Categoria,Ingresos,Costos,Margen,Unidades,Lineas FROM GlobalTech_BI.VentasMensuales EXCEPT SELECT * FROM #Detalle)
 THROW 50025,N'Tabla materializada no concilia con hechos.',1;
DROP TABLE #Detalle;
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
-- Mismo resultado de las dos consultas siguientes; ejecutar varias veces para medir.
SELECT f.FechaKey/100 AnioMes,p.Categoria,SUM(f.IngresoTotal) Ingresos,SUM(f.Margen) Margen
FROM GlobalTech_DW.FactVentas f JOIN GlobalTech_DW.DimProducto p ON p.ProductoKey=f.ProductoKey
WHERE f.FechaKey BETWEEN 20250101 AND 20251231
GROUP BY f.FechaKey/100,p.Categoria ORDER BY AnioMes,p.Categoria;
SELECT AnioMes,Categoria,SUM(Ingresos) Ingresos,SUM(Margen) Margen
FROM GlobalTech_BI.VentasMensuales WHERE AnioMes BETWEEN 202501 AND 202512
GROUP BY AnioMes,Categoria ORDER BY AnioMes,Categoria;
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
GO




-----### evidencias fase 1 y fase 2

SELECT 'DimFecha' AS Tabla, COUNT_BIG(*) AS Registros
FROM GlobalTech_DW.DimFecha

UNION ALL
SELECT 'DimProducto', COUNT_BIG(*)
FROM GlobalTech_DW.DimProducto

UNION ALL
SELECT 'DimCliente', COUNT_BIG(*)
FROM GlobalTech_DW.DimCliente

UNION ALL
SELECT 'DimSucursal', COUNT_BIG(*)
FROM GlobalTech_DW.DimSucursal

UNION ALL
SELECT 'DimVendedor', COUNT_BIG(*)
FROM GlobalTech_DW.DimVendedor

UNION ALL
SELECT 'FactVentas', COUNT_BIG(*)
FROM GlobalTech_DW.FactVentas;


---### Resultado ETL
SELECT *
FROM GlobalTech_ETL.Lote
ORDER BY LoteID DESC;

---### Incidencias detectadas en limpieza
SELECT
    Tipo,
    Motivo,
    COUNT_BIG(*) AS Registros
FROM GlobalTech_ETL.Incidencia
GROUP BY Tipo, Motivo
ORDER BY Registros DESC;


---### validación de indicadores estrategicos

SELECT *
FROM GlobalTech_BI.vw_KPI;