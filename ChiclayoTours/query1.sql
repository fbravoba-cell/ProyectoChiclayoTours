CREATE DATABASE IF NOT EXISTS ChiclayoTours
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;
USE ChiclayoTours;

CREATE TABLE IF NOT EXISTS rol (
  id_rol     INT AUTO_INCREMENT PRIMARY KEY,
  nombre_rol VARCHAR(30) NOT NULL UNIQUE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS usuario (
  id_usuario  INT AUTO_INCREMENT PRIMARY KEY,
  nombre      VARCHAR(100) NOT NULL,
  dni         VARCHAR(8)   NOT NULL,
  correo      VARCHAR(100) NOT NULL,
  telefono    VARCHAR(20)  NOT NULL,
  `contraseña` VARCHAR(200) NOT NULL,
  CONSTRAINT uk_usuario_correo UNIQUE (correo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS usuario_rol (
  id_usuario INT NOT NULL,
  id_rol     INT NOT NULL,
  PRIMARY KEY (id_usuario, id_rol),
  CONSTRAINT fk_usuario_rol_usuario FOREIGN KEY (id_usuario)
    REFERENCES usuario (id_usuario) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_usuario_rol_rol FOREIGN KEY (id_rol)
    REFERENCES rol (id_rol) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- LUGARES --
CREATE TABLE IF NOT EXISTS lugar_turistico (
  id              INT AUTO_INCREMENT PRIMARY KEY,
  nombre          VARCHAR(120) NOT NULL,
  descripcion     TEXT,
  precio_entrada  DECIMAL(10,2) NOT NULL,
  imagen_url      VARCHAR(255)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- PAQUETES --
CREATE TABLE IF NOT EXISTS paquete_turistico (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  nombre      VARCHAR(100) NOT NULL,
  descripcion TEXT,
  precio      DECIMAL(10,2) NOT NULL,
  imagen_url  VARCHAR(255)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS paquete_lugar (
  id_paquete INT NOT NULL,
  id_lugar   INT NOT NULL,
  PRIMARY KEY (id_paquete, id_lugar),
  CONSTRAINT fk_paquete_lugar_paquete FOREIGN KEY (id_paquete)
    REFERENCES paquete_turistico (id) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_paquete_lugar_lugar FOREIGN KEY (id_lugar)
    REFERENCES lugar_turistico (id) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- RESERVAS --
CREATE TABLE IF NOT EXISTS reserva (
  id              BIGINT AUTO_INCREMENT PRIMARY KEY,
  codigo          VARCHAR(30) NOT NULL,
  nombre_cliente  VARCHAR(120) NOT NULL,
  correo          VARCHAR(120) NOT NULL,
  telefono        VARCHAR(20)  NOT NULL,
  estado          ENUM('CANCELADO','PAGADO','PENDIENTE') NOT NULL,
  total           DECIMAL(10,2) NOT NULL,
  fecha_creacion  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT uk_reserva_codigo UNIQUE (codigo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS reserva_item (
  id           BIGINT AUTO_INCREMENT PRIMARY KEY,
  id_reserva   BIGINT NOT NULL,
  tipo         ENUM('LUGAR','PAQUETE') NOT NULL,
  id_lugar     INT NULL,
  id_paquete   INT NULL,
  cantidad     INT NOT NULL,
  precio_unit  DECIMAL(10,2) NOT NULL,
  subtotal     DECIMAL(10,2) NOT NULL,

  CONSTRAINT fk_item_reserva FOREIGN KEY (id_reserva)
    REFERENCES reserva (id) ON DELETE CASCADE ON UPDATE CASCADE,

  CONSTRAINT fk_item_lugar FOREIGN KEY (id_lugar)
    REFERENCES lugar_turistico (id) ON DELETE SET NULL ON UPDATE CASCADE,

  CONSTRAINT fk_item_paquete FOREIGN KEY (id_paquete)
    REFERENCES paquete_turistico (id) ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Índices
CREATE INDEX idx_reserva_fecha  ON reserva (fecha_creacion);
CREATE INDEX idx_reserva_estado ON reserva (estado);
CREATE INDEX idx_item_reserva   ON reserva_item (id_reserva);
CREATE INDEX idx_item_tipo      ON reserva_item (tipo);

-- TRIGGERS --
DELIMITER $$

CREATE TRIGGER trg_reserva_item_bi
BEFORE INSERT ON reserva_item
FOR EACH ROW
BEGIN
  IF NEW.tipo = 'LUGAR' THEN
    IF NEW.id_lugar IS NULL OR NEW.id_paquete IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ítem LUGAR requiere id_lugar y NO debe tener id_paquete';
    END IF;
  ELSEIF NEW.tipo = 'PAQUETE' THEN
    IF NEW.id_paquete IS NULL OR NEW.id_lugar IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ítem PAQUETE requiere id_paquete y NO debe tener id_lugar';
    END IF;
  ELSE
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Tipo inválido en reserva_item';
  END IF;

  IF NEW.cantidad <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cantidad debe ser > 0';
  END IF;
  IF NEW.precio_unit < 0 OR NEW.subtotal < 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Precios/subtotales no pueden ser negativos';
  END IF;
END $$

CREATE TRIGGER trg_reserva_item_bu
BEFORE UPDATE ON reserva_item
FOR EACH ROW
BEGIN
  IF NEW.tipo = 'LUGAR' THEN
    IF NEW.id_lugar IS NULL OR NEW.id_paquete IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ítem LUGAR requiere id_lugar y NO debe tener id_paquete';
    END IF;
  ELSEIF NEW.tipo = 'PAQUETE' THEN
    IF NEW.id_paquete IS NULL OR NEW.id_lugar IS NOT NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ítem PAQUETE requiere id_paquete y NO debe tener id_lugar';
    END IF;
  ELSE
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Tipo inválido en reserva_item';
  END IF;

  IF NEW.cantidad <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cantidad debe ser > 0';
  END IF;
  IF NEW.precio_unit < 0 OR NEW.subtotal < 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Precios/subtotales no pueden ser negativos';
  END IF;
END $$
DELIMITER ;

-- FUNCIÓN Y PROCEDIMIENTOS PARA CREAR RESERVAS --
DELIMITER $$

CREATE FUNCTION fn_codigo_reserva(prefijo VARCHAR(3))
RETURNS VARCHAR(30)
DETERMINISTIC
BEGIN
  RETURN CONCAT(prefijo, '-', DATE_FORMAT(NOW(), '%Y%m%d'), '-', LPAD(FLOOR(RAND()*999)+1, 3, '0'));
END $$

CREATE PROCEDURE sp_crear_reserva_lugar(
  IN  p_nombre     VARCHAR(120),
  IN  p_correo     VARCHAR(120),
  IN  p_telefono   VARCHAR(20),
  IN  p_id_lugar   INT,
  IN  p_cantidad   INT,
  OUT p_reserva_id BIGINT
)
BEGIN
  DECLARE v_precio DECIMAL(10,2);
  DECLARE v_subtotal DECIMAL(10,2);
  DECLARE v_total DECIMAL(10,2);
  DECLARE v_codigo VARCHAR(30);

  SELECT precio_entrada INTO v_precio FROM lugar_turistico WHERE id = p_id_lugar;
  IF v_precio IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Lugar no encontrado';
  END IF;

  SET v_subtotal = v_precio * p_cantidad;
  SET v_total = v_subtotal;
  SET v_codigo = fn_codigo_reserva('CHL');

  INSERT INTO reserva (codigo, nombre_cliente, correo, telefono, estado, total, fecha_creacion)
  VALUES (v_codigo, p_nombre, p_correo, p_telefono, 'PENDIENTE', v_total, NOW());
  SET p_reserva_id = LAST_INSERT_ID();

  INSERT INTO reserva_item (id_reserva, tipo, id_lugar, id_paquete, cantidad, precio_unit, subtotal)
  VALUES (p_reserva_id, 'LUGAR', p_id_lugar, NULL, p_cantidad, v_precio, v_subtotal);
END $$

CREATE PROCEDURE sp_crear_reserva_paquete(
  IN  p_nombre     VARCHAR(120),
  IN  p_correo     VARCHAR(120),
  IN  p_telefono   VARCHAR(20),
  IN  p_id_paquete INT,
  IN  p_cantidad   INT,
  OUT p_reserva_id BIGINT
)
BEGIN
  DECLARE v_precio DECIMAL(10,2);
  DECLARE v_subtotal DECIMAL(10,2);
  DECLARE v_total DECIMAL(10,2);
  DECLARE v_codigo VARCHAR(30);

  SELECT precio INTO v_precio FROM paquete_turistico WHERE id = p_id_paquete;
  IF v_precio IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Paquete no encontrado';
  END IF;

  SET v_subtotal = v_precio * p_cantidad;
  SET v_total = v_subtotal;
  SET v_codigo = fn_codigo_reserva('CHP');

  INSERT INTO reserva (codigo, nombre_cliente, correo, telefono, estado, total, fecha_creacion)
  VALUES (v_codigo, p_nombre, p_correo, p_telefono, 'PENDIENTE', v_total, NOW());
  SET p_reserva_id = LAST_INSERT_ID();

  INSERT INTO reserva_item (id_reserva, tipo, id_lugar, id_paquete, cantidad, precio_unit, subtotal)
  VALUES (p_reserva_id, 'PAQUETE', NULL, p_id_paquete, p_cantidad, v_precio, v_subtotal);
END $$

DELIMITER ;

-- COMPROBANTE--
CREATE OR REPLACE VIEW v_reserva_comprobante AS
SELECT
  r.id,
  r.codigo,
  r.nombre_cliente,
  r.correo,
  r.telefono,
  r.estado,
  r.total,
  r.fecha_creacion
FROM reserva r;

CREATE OR REPLACE VIEW v_reserva_items AS
SELECT
  i.id_reserva,
  i.id AS id_item,
  i.tipo,
  COALESCE(l.nombre, p.nombre) AS descripcion,
  i.cantidad,
  i.precio_unit,
  i.subtotal
FROM reserva_item i
LEFT JOIN lugar_turistico l ON l.id = i.id_lugar
LEFT JOIN paquete_turistico p ON p.id = i.id_paquete;

-- Rol USER
INSERT INTO rol (nombre_rol)
VALUES ('ROLE_USER') AS newrow
ON DUPLICATE KEY UPDATE nombre_rol = newrow.nombre_rol;

-- Rol ADMIN
INSERT INTO rol (nombre_rol)
VALUES ('ROLE_ADMIN') AS newrow
ON DUPLICATE KEY UPDATE nombre_rol = newrow.nombre_rol;
