-- =====================================================================
-- 01_schema.sql
-- Інформаційна система обліку товарів та управління їх переміщенням
-- СУБД: MySQL 8.0 (потрібна 8.0.16+ для дії CHECK-обмежень)
-- Автор: Ткачук А. О., група П-31
-- Скрипт повторюваний: можна запускати на чистому сервері кілька разів.
-- =====================================================================

DROP DATABASE IF EXISTS warehouse_db;
CREATE DATABASE warehouse_db
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;
USE warehouse_db;
SET NAMES utf8mb4;

-- ---------------------------------------------------------------------
-- Довідники
-- ---------------------------------------------------------------------

CREATE TABLE categories (
  category_id  INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  name         VARCHAR(80)   NOT NULL,
  description  VARCHAR(255)  NULL,
  PRIMARY KEY (category_id),
  CONSTRAINT uq_categories_name UNIQUE (name)
) ENGINE=InnoDB COMMENT='Довідник категорій товарів';

CREATE TABLE units (
  unit_id  INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  code     VARCHAR(10)   NOT NULL,
  name     VARCHAR(40)   NOT NULL,
  PRIMARY KEY (unit_id),
  CONSTRAINT uq_units_code UNIQUE (code),
  CONSTRAINT uq_units_name UNIQUE (name)
) ENGINE=InnoDB COMMENT='Довідник одиниць виміру';

CREATE TABLE suppliers (
  supplier_id     INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  name            VARCHAR(120)  NOT NULL,
  edrpou          CHAR(8)       NOT NULL,
  contact_person  VARCHAR(100)  NOT NULL,
  phone           VARCHAR(20)   NOT NULL,
  email           VARCHAR(100)  NULL,
  city            VARCHAR(60)   NOT NULL,
  is_active       TINYINT       NOT NULL DEFAULT 1,
  PRIMARY KEY (supplier_id),
  CONSTRAINT uq_suppliers_edrpou UNIQUE (edrpou),
  CONSTRAINT chk_suppliers_edrpou CHECK (edrpou REGEXP '^[0-9]{8}$'),
  CONSTRAINT chk_suppliers_active CHECK (is_active IN (0, 1))
) ENGINE=InnoDB COMMENT='Постачальники';

CREATE TABLE warehouses (
  warehouse_id    INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  code            VARCHAR(10)   NOT NULL,
  name            VARCHAR(100)  NOT NULL,
  warehouse_type  ENUM('central','regional','shop') NOT NULL,
  city            VARCHAR(60)   NOT NULL,
  address         VARCHAR(150)  NOT NULL,
  is_active       TINYINT       NOT NULL DEFAULT 1,
  PRIMARY KEY (warehouse_id),
  CONSTRAINT uq_warehouses_code UNIQUE (code),
  CONSTRAINT chk_warehouses_active CHECK (is_active IN (0, 1))
) ENGINE=InnoDB COMMENT='Склади та торгові точки';

-- ---------------------------------------------------------------------
-- Основні сутності
-- ---------------------------------------------------------------------

CREATE TABLE employees (
  employee_id  INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  last_name    VARCHAR(50)   NOT NULL,
  first_name   VARCHAR(50)   NOT NULL,
  middle_name  VARCHAR(50)   NULL,
  job_title    VARCHAR(60)   NOT NULL,
  phone        VARCHAR(20)   NULL,
  email        VARCHAR(100)  NULL,
  warehouse_id INT UNSIGNED  NULL COMMENT 'місце роботи; NULL — головний офіс',
  hired_at     DATE          NOT NULL,
  is_active    TINYINT       NOT NULL DEFAULT 1,
  PRIMARY KEY (employee_id),
  CONSTRAINT uq_employees_email UNIQUE (email),
  CONSTRAINT chk_employees_active CHECK (is_active IN (0, 1)),
  CONSTRAINT fk_employees_warehouse
    FOREIGN KEY (warehouse_id) REFERENCES warehouses (warehouse_id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB COMMENT='Працівники';

CREATE TABLE products (
  product_id      INT UNSIGNED   NOT NULL AUTO_INCREMENT,
  sku             VARCHAR(20)    NOT NULL COMMENT 'артикул',
  name            VARCHAR(150)   NOT NULL,
  brand           VARCHAR(60)    NULL,
  category_id     INT UNSIGNED   NOT NULL,
  unit_id         INT UNSIGNED   NOT NULL,
  purchase_price  DECIMAL(10,2)  NOT NULL,
  retail_price    DECIMAL(10,2)  NOT NULL,
  min_stock       INT UNSIGNED   NOT NULL DEFAULT 0 COMMENT 'мінімальний залишок по мережі',
  is_active       TINYINT        NOT NULL DEFAULT 1,
  created_at      DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (product_id),
  CONSTRAINT uq_products_sku UNIQUE (sku),
  CONSTRAINT chk_products_prices CHECK (purchase_price >= 0 AND retail_price >= purchase_price),
  CONSTRAINT chk_products_active CHECK (is_active IN (0, 1)),
  CONSTRAINT fk_products_category
    FOREIGN KEY (category_id) REFERENCES categories (category_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_products_unit
    FOREIGN KEY (unit_id) REFERENCES units (unit_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  INDEX idx_products_name (name)
) ENGINE=InnoDB COMMENT='Номенклатура товарів';

-- Зв'язок M:N «склад — товар» з атрибутом «кількість»
CREATE TABLE stock_balances (
  warehouse_id  INT UNSIGNED  NOT NULL,
  product_id    INT UNSIGNED  NOT NULL,
  quantity      INT           NOT NULL DEFAULT 0,
  updated_at    TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (warehouse_id, product_id),
  CONSTRAINT chk_stock_quantity CHECK (quantity >= 0),
  CONSTRAINT fk_stock_warehouse
    FOREIGN KEY (warehouse_id) REFERENCES warehouses (warehouse_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_stock_product
    FOREIGN KEY (product_id) REFERENCES products (product_id)
    ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB COMMENT='Поточні залишки товарів по складах';

-- ---------------------------------------------------------------------
-- Надходження від постачальників
-- ---------------------------------------------------------------------

CREATE TABLE receipts (
  receipt_id        INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  doc_number        VARCHAR(20)   NOT NULL,
  supplier_id       INT UNSIGNED  NOT NULL,
  warehouse_id      INT UNSIGNED  NOT NULL,
  employee_id       INT UNSIGNED  NOT NULL COMMENT 'хто прийняв товар',
  receipt_date      DATE          NOT NULL,
  supplier_invoice  VARCHAR(30)   NULL COMMENT 'номер накладної постачальника',
  status            ENUM('draft','posted','cancelled') NOT NULL DEFAULT 'draft',
  note              VARCHAR(255)  NULL,
  created_at        DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (receipt_id),
  CONSTRAINT uq_receipts_doc UNIQUE (doc_number),
  CONSTRAINT fk_receipts_supplier
    FOREIGN KEY (supplier_id) REFERENCES suppliers (supplier_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_receipts_warehouse
    FOREIGN KEY (warehouse_id) REFERENCES warehouses (warehouse_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_receipts_employee
    FOREIGN KEY (employee_id) REFERENCES employees (employee_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  INDEX idx_receipts_date (receipt_date)
) ENGINE=InnoDB COMMENT='Накладні надходження';

CREATE TABLE receipt_items (
  receipt_item_id  INT UNSIGNED   NOT NULL AUTO_INCREMENT,
  receipt_id       INT UNSIGNED   NOT NULL,
  product_id       INT UNSIGNED   NOT NULL,
  quantity         INT UNSIGNED   NOT NULL,
  unit_price       DECIMAL(10,2)  NOT NULL COMMENT 'закупівельна ціна за одиницю',
  PRIMARY KEY (receipt_item_id),
  CONSTRAINT uq_receipt_items UNIQUE (receipt_id, product_id),
  CONSTRAINT chk_receipt_items_qty CHECK (quantity > 0),
  CONSTRAINT chk_receipt_items_price CHECK (unit_price >= 0),
  CONSTRAINT fk_receipt_items_receipt
    FOREIGN KEY (receipt_id) REFERENCES receipts (receipt_id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_receipt_items_product
    FOREIGN KEY (product_id) REFERENCES products (product_id)
    ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB COMMENT='Рядки накладних надходження';

-- ---------------------------------------------------------------------
-- Переміщення між складами
-- ---------------------------------------------------------------------
-- УВАГА: у MySQL не можна поєднувати CHECK і посилальні дії CASCADE/SET NULL
-- на одних і тих самих стовпцях, тому FK на from_warehouse_id/to_warehouse_id
-- мають типову поведінку (RESTRICT) без явних ON DELETE / ON UPDATE.

CREATE TABLE transfers (
  transfer_id               INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  doc_number                VARCHAR(20)   NOT NULL,
  from_warehouse_id         INT UNSIGNED  NOT NULL,
  to_warehouse_id           INT UNSIGNED  NOT NULL,
  created_by_employee_id    INT UNSIGNED  NOT NULL,
  received_by_employee_id   INT UNSIGNED  NULL,
  status                    ENUM('draft','in_transit','received','cancelled') NOT NULL DEFAULT 'draft',
  created_at                DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
  shipped_at                DATETIME      NULL,
  received_at               DATETIME      NULL,
  note                      VARCHAR(255)  NULL,
  PRIMARY KEY (transfer_id),
  CONSTRAINT uq_transfers_doc UNIQUE (doc_number),
  CONSTRAINT chk_transfers_warehouses CHECK (from_warehouse_id <> to_warehouse_id),
  CONSTRAINT chk_transfers_dates CHECK (
        (shipped_at  IS NULL OR shipped_at  >= created_at)
    AND (received_at IS NULL OR (shipped_at IS NOT NULL AND received_at >= shipped_at))
  ),
  CONSTRAINT chk_transfers_status CHECK (
       (status = 'draft'      AND shipped_at IS NULL     AND received_at IS NULL)
    OR (status = 'in_transit' AND shipped_at IS NOT NULL AND received_at IS NULL)
    OR (status = 'received'   AND shipped_at IS NOT NULL AND received_at IS NOT NULL)
    OR (status = 'cancelled'  AND received_at IS NULL)
  ),
  CONSTRAINT fk_transfers_from FOREIGN KEY (from_warehouse_id) REFERENCES warehouses (warehouse_id),
  CONSTRAINT fk_transfers_to   FOREIGN KEY (to_warehouse_id)   REFERENCES warehouses (warehouse_id),
  CONSTRAINT fk_transfers_creator
    FOREIGN KEY (created_by_employee_id) REFERENCES employees (employee_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_transfers_receiver
    FOREIGN KEY (received_by_employee_id) REFERENCES employees (employee_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  INDEX idx_transfers_status_created (status, created_at)
) ENGINE=InnoDB COMMENT='Документи переміщення товарів між складами';

CREATE TABLE transfer_items (
  transfer_item_id  INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  transfer_id       INT UNSIGNED  NOT NULL,
  product_id        INT UNSIGNED  NOT NULL,
  quantity          INT UNSIGNED  NOT NULL,
  PRIMARY KEY (transfer_item_id),
  CONSTRAINT uq_transfer_items UNIQUE (transfer_id, product_id),
  CONSTRAINT chk_transfer_items_qty CHECK (quantity > 0),
  CONSTRAINT fk_transfer_items_transfer
    FOREIGN KEY (transfer_id) REFERENCES transfers (transfer_id)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_transfer_items_product
    FOREIGN KEY (product_id) REFERENCES products (product_id)
    ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB COMMENT='Рядки документів переміщення';

-- ---------------------------------------------------------------------
-- Журнал руху товарів (незмінний: записи лише додаються)
-- ---------------------------------------------------------------------

CREATE TABLE stock_movements (
  movement_id      BIGINT UNSIGNED  NOT NULL AUTO_INCREMENT,
  warehouse_id     INT UNSIGNED     NOT NULL,
  product_id       INT UNSIGNED     NOT NULL,
  movement_type    ENUM('receipt','transfer_out','transfer_in','adjustment') NOT NULL,
  quantity_change  INT              NOT NULL COMMENT '+ прихід, − витрата',
  receipt_id       INT UNSIGNED     NULL,
  transfer_id      INT UNSIGNED     NULL,
  employee_id      INT UNSIGNED     NULL,
  created_at       DATETIME         NOT NULL DEFAULT CURRENT_TIMESTAMP,
  comment          VARCHAR(255)     NULL,
  PRIMARY KEY (movement_id),
  CONSTRAINT chk_movements_qty CHECK (quantity_change <> 0),
  CONSTRAINT fk_movements_warehouse
    FOREIGN KEY (warehouse_id) REFERENCES warehouses (warehouse_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_movements_product
    FOREIGN KEY (product_id) REFERENCES products (product_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_movements_receipt
    FOREIGN KEY (receipt_id) REFERENCES receipts (receipt_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_movements_transfer
    FOREIGN KEY (transfer_id) REFERENCES transfers (transfer_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_movements_employee
    FOREIGN KEY (employee_id) REFERENCES employees (employee_id)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB COMMENT='Журнал руху товарів';