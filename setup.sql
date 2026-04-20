-- ============================================================
--  WHEELS24/7 — Car Showroom DBMS
--  File   : setup.sql
--  Run in : phpMyAdmin or MySQL CLI
--  Creates database, tables, views, triggers, sample data
-- ============================================================

CREATE DATABASE IF NOT EXISTS wheels247;
USE wheels247;

-- ------------------------------------------------------------
-- TABLE: Cars
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS Cars (
    car_id      INT AUTO_INCREMENT PRIMARY KEY,
    brand       VARCHAR(50)  NOT NULL,
    model       VARCHAR(50)  NOT NULL,
    year        YEAR         NOT NULL,
    color       VARCHAR(30)  NOT NULL,
    fuel_type   ENUM('Petrol','Diesel','Electric','Hybrid','CNG') NOT NULL,
    price       DECIMAL(12,2) NOT NULL CHECK(price > 0),
    stock_qty   INT          NOT NULL DEFAULT 1,
    CONSTRAINT chk_stock CHECK(stock_qty >= 0),
    UNIQUE KEY uq_car (brand, model, year, color)
);

-- ------------------------------------------------------------
-- TABLE: Customers
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS Customers (
    customer_id INT AUTO_INCREMENT PRIMARY KEY,
    name        VARCHAR(80)  NOT NULL,
    phone       VARCHAR(15)  NOT NULL UNIQUE,
    email       VARCHAR(100) UNIQUE,
    address     TEXT,
    dob         DATE
);

-- ------------------------------------------------------------
-- TABLE: Employees
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS Employees (
    emp_id      INT AUTO_INCREMENT PRIMARY KEY,
    name        VARCHAR(80)  NOT NULL,
    role        ENUM('Sales Executive','Manager','Technician','Receptionist') NOT NULL,
    salary      DECIMAL(10,2) NOT NULL CHECK(salary > 0),
    hire_date   DATE         NOT NULL,
    phone       VARCHAR(15)  NOT NULL UNIQUE
);

-- ------------------------------------------------------------
-- TABLE: Sales
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS Sales (
    sale_id      INT AUTO_INCREMENT PRIMARY KEY,
    car_id       INT          NOT NULL,
    customer_id  INT          NOT NULL,
    emp_id       INT          NOT NULL,
    sale_date    DATE         NOT NULL DEFAULT (CURRENT_DATE),
    amount       DECIMAL(12,2) NOT NULL CHECK(amount > 0),
    payment_mode ENUM('Cash','Card','Loan','UPI') NOT NULL,
    FOREIGN KEY (car_id)      REFERENCES Cars(car_id),
    FOREIGN KEY (customer_id) REFERENCES Customers(customer_id),
    FOREIGN KEY (emp_id)      REFERENCES Employees(emp_id)
);

-- ------------------------------------------------------------
-- TABLE: Test_Drives
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS Test_Drives (
    td_id       INT AUTO_INCREMENT PRIMARY KEY,
    car_id      INT          NOT NULL,
    customer_id INT          NOT NULL,
    emp_id      INT          NOT NULL,
    td_date     DATE         NOT NULL DEFAULT (CURRENT_DATE),
    feedback    TEXT,
    FOREIGN KEY (car_id)      REFERENCES Cars(car_id),
    FOREIGN KEY (customer_id) REFERENCES Customers(customer_id),
    FOREIGN KEY (emp_id)      REFERENCES Employees(emp_id)
);

-- ------------------------------------------------------------
-- TABLE: Service_Records
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS Service_Records (
    service_id   INT AUTO_INCREMENT PRIMARY KEY,
    car_id       INT          NOT NULL,
    customer_id  INT          NOT NULL,
    service_date DATE         NOT NULL DEFAULT (CURRENT_DATE),
    description  TEXT         NOT NULL,
    cost         DECIMAL(10,2) NOT NULL CHECK(cost >= 0),
    FOREIGN KEY (car_id)      REFERENCES Cars(car_id),
    FOREIGN KEY (customer_id) REFERENCES Customers(customer_id)
);

-- ------------------------------------------------------------
-- TABLE: Stock_Log
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS Stock_Log (
    log_id      INT AUTO_INCREMENT PRIMARY KEY,
    car_id      INT         NOT NULL,
    change_type VARCHAR(30) NOT NULL,
    qty_change  INT         NOT NULL,
    logged_at   DATETIME    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (car_id) REFERENCES Cars(car_id)
);

-- ============================================================
--  TRIGGERS
-- ============================================================

DELIMITER $$

-- TRIGGER 1: Block sale if out of stock (Consistency — ACID)
CREATE TRIGGER trg_check_stock
BEFORE INSERT ON Sales
FOR EACH ROW
BEGIN
    DECLARE available INT;
    SELECT stock_qty INTO available FROM Cars WHERE car_id = NEW.car_id;
    IF available < 1 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Car is out of stock. Sale cannot proceed.';
    END IF;
END$$

-- TRIGGER 2: Reduce stock after sale + log it (Atomicity)
CREATE TRIGGER trg_reduce_stock
AFTER INSERT ON Sales
FOR EACH ROW
BEGIN
    UPDATE Cars SET stock_qty = stock_qty - 1 WHERE car_id = NEW.car_id;
    INSERT INTO Stock_Log(car_id, change_type, qty_change)
    VALUES (NEW.car_id, 'SALE', -1);
END$$

-- TRIGGER 3: Flag high service cost
CREATE TRIGGER trg_high_service_alert
AFTER INSERT ON Service_Records
FOR EACH ROW
BEGIN
    IF NEW.cost > 50000 THEN
        INSERT INTO Stock_Log(car_id, change_type, qty_change)
        VALUES (NEW.car_id, 'HIGH_SERVICE_COST_ALERT', 0);
    END IF;
END$$

DELIMITER ;

-- ============================================================
--  VIEWS
-- ============================================================

CREATE OR REPLACE VIEW vw_sales_detail AS
SELECT
    s.sale_id,
    s.sale_date,
    CONCAT(c.brand,' ',c.model,' (',c.year,')') AS car,
    cu.name    AS customer_name,
    cu.phone   AS customer_phone,
    e.name     AS sold_by,
    s.amount,
    s.payment_mode
FROM Sales s
INNER JOIN Cars      c  ON s.car_id      = c.car_id
INNER JOIN Customers cu ON s.customer_id = cu.customer_id
INNER JOIN Employees e  ON s.emp_id      = e.emp_id;

CREATE OR REPLACE VIEW vw_monthly_sales AS
SELECT
    DATE_FORMAT(sale_date,'%Y-%m') AS month,
    COUNT(*)                        AS total_sales,
    ROUND(SUM(amount),2)            AS total_revenue,
    ROUND(AVG(amount),2)            AS avg_sale_value
FROM Sales
GROUP BY DATE_FORMAT(sale_date,'%Y-%m')
ORDER BY month DESC;

CREATE OR REPLACE VIEW vw_top_employees AS
SELECT
    e.emp_id,
    e.name,
    e.role,
    COUNT(s.sale_id)                      AS total_sales,
    ROUND(COALESCE(SUM(s.amount),0),2)    AS revenue_generated
FROM Employees e
LEFT JOIN Sales s ON e.emp_id = s.emp_id
GROUP BY e.emp_id
ORDER BY total_sales DESC;

CREATE OR REPLACE VIEW vw_leads AS
SELECT
    cu.customer_id,
    cu.name,
    cu.phone,
    cu.email,
    COUNT(td.td_id) AS test_drives_done
FROM Customers cu
LEFT JOIN Sales       s  ON cu.customer_id = s.customer_id
LEFT JOIN Test_Drives td ON cu.customer_id = td.customer_id
WHERE s.sale_id IS NULL
GROUP BY cu.customer_id;

CREATE OR REPLACE VIEW vw_inventory AS
SELECT
    car_id, brand, model, year, color, fuel_type, price, stock_qty,
    CASE
        WHEN stock_qty = 0 THEN 'Out of Stock'
        WHEN stock_qty <= 2 THEN 'Low Stock'
        ELSE 'Available'
    END AS status
FROM Cars
ORDER BY brand, model;

-- ============================================================
--  STORED PROCEDURES
-- ============================================================

DELIMITER $$

CREATE PROCEDURE sp_add_sale(
    IN p_car_id INT, IN p_customer_id INT, IN p_emp_id INT,
    IN p_amount DECIMAL(12,2), IN p_payment_mode VARCHAR(10)
)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;
    START TRANSACTION;
        INSERT INTO Sales(car_id, customer_id, emp_id, sale_date, amount, payment_mode)
        VALUES (p_car_id, p_customer_id, p_emp_id, CURDATE(), p_amount, p_payment_mode);
    COMMIT;
END$$

CREATE PROCEDURE sp_register_customer(
    IN p_name VARCHAR(80), IN p_phone VARCHAR(15),
    IN p_email VARCHAR(100), IN p_address TEXT, IN p_dob DATE
)
BEGIN
    INSERT INTO Customers(name, phone, email, address, dob)
    VALUES (p_name, p_phone, NULLIF(p_email,''), p_address, NULLIF(p_dob,'0000-00-00'));
END$$

DELIMITER ;

-- ============================================================
--  SAMPLE DATA
-- ============================================================

INSERT INTO Cars (brand,model,year,color,fuel_type,price,stock_qty) VALUES
('Maruti Suzuki','Swift',      2023,'Red',    'Petrol',   650000, 4),
('Maruti Suzuki','Baleno',     2023,'White',  'Petrol',   780000, 3),
('Hyundai',      'Creta',      2024,'Black',  'Diesel',  1150000, 2),
('Hyundai',      'i20',        2023,'Blue',   'Petrol',   780000, 5),
('Tata',         'Nexon EV',   2024,'White',  'Electric',1650000, 2),
('Tata',         'Punch',      2023,'Orange', 'Petrol',   680000, 6),
('Honda',        'City',       2024,'Silver', 'Petrol',  1180000, 3),
('Kia',          'Seltos',     2024,'Grey',   'Diesel',  1350000, 2),
('Mahindra',     'Scorpio N',  2024,'Black',  'Diesel',  1850000, 2),
('Toyota',       'Innova HyCross',2024,'White','Hybrid', 2100000, 2);

INSERT INTO Customers (name,phone,email,address,dob) VALUES
('Arjun Sharma', '9876543210','arjun.sharma@gmail.com',  'Delhi',     '1995-03-14'),
('Priya Mehta',  '9812345678','priya.mehta@gmail.com',   'Mumbai',    '1990-07-22'),
('Rahul Verma',  '9745123456','rahul.verma@yahoo.com',   'Jaipur',    '1988-11-05'),
('Sneha Patel',  '9654321789','sneha.patel@gmail.com',   'Ahmedabad', '1997-01-30'),
('Vikram Singh', '9534567890','vikram.singh@outlook.com','Lucknow',   '1985-06-18'),
('Anjali Gupta', '9423456789','anjali.g@gmail.com',      'Pune',      '1993-09-09'),
('Deepak Nair',  '9312345678', NULL,                     'Bangalore', '1980-04-25'),
('Kavita Reddy', '9201234567','kavita.r@gmail.com',      'Hyderabad', '1999-12-03'),
('Mohit Joshi',  '9109876543', NULL,                     'Chandigarh','1992-08-17'),
('Ritu Agarwal', '9098765432','ritu.a@gmail.com',        'Kolkata',   '1996-05-11');

INSERT INTO Employees (name,role,salary,hire_date,phone) VALUES
('Suresh Kumar', 'Manager',         75000,'2019-06-01','9111222333'),
('Anita Bose',   'Sales Executive', 35000,'2021-03-15','9222333444'),
('Ramesh Yadav', 'Sales Executive', 33000,'2021-07-01','9333444555'),
('Pooja Sharma', 'Receptionist',    28000,'2022-01-10','9444555666'),
('Nitin Khanna', 'Sales Executive', 34000,'2020-11-20','9555666777'),
('Meena Iyer',   'Technician',      30000,'2020-05-05','9666777888');

INSERT INTO Sales (car_id,customer_id,emp_id,sale_date,amount,payment_mode) VALUES
(1,1,2,'2024-01-10', 650000,'Cash'),
(3,2,5,'2024-01-18',1150000,'Loan'),
(4,3,2,'2024-02-05', 780000,'Card'),
(6,4,3,'2024-02-14', 680000,'UPI'),
(7,5,5,'2024-03-01',1180000,'Loan'),
(2,6,2,'2024-03-22', 780000,'Cash'),
(8,1,5,'2024-04-10',1350000,'Loan'),
(5,7,3,'2024-04-28',1650000,'Card'),
(9,8,5,'2024-05-15',1850000,'Loan'),
(10,2,2,'2024-06-01',2100000,'Loan');

INSERT INTO Test_Drives (car_id,customer_id,emp_id,td_date,feedback) VALUES
(3, 9,2,'2024-01-08','Very smooth drive, loved the diesel performance'),
(5,10,3,'2024-02-10','Excellent EV range, quiet cabin'),
(1, 9,2,'2024-03-05','Great for city, affordable'),
(8, 6,5,'2024-04-01','Premium feel, a bit pricey'),
(2,10,3,'2024-04-20','Good mileage, comfortable'),
(7, 3,2,'2024-05-03','Best in class sedan feel'),
(4, 8,5,'2024-05-25','Fun hatchback, sporty'),
(9,10,3,'2024-06-02','Very powerful, great road presence');

INSERT INTO Service_Records (car_id,customer_id,service_date,description,cost) VALUES
(1,1,'2024-07-15','Oil change and filter replacement',         3500),
(3,2,'2024-07-20','Brake pad replacement and wheel alignment',12000),
(4,3,'2024-08-02','AC servicing and coolant refill',           6500),
(7,5,'2024-08-10','Full body wash and engine tune-up',         8000),
(5,7,'2024-08-25','Battery diagnostics and software update',  15000),
(2,6,'2024-09-05','Tyre rotation and balancing',               4500),
(8,1,'2024-09-18','Suspension check and steering fluid',       9500),
(9,8,'2024-10-01','Full service and accidental dent repair',  55000);
