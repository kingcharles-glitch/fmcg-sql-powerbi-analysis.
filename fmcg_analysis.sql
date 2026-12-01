-- FMCG Sales Analysis: cleaning, keys and analysis
-- Run each step separately in SSMS (highlight, then Execute).

USE [FMCG DB];
GO

-- 1. PRODUCTS: tidy price column
ALTER TABLE dbo.products ALTER COLUMN UnitPrice DECIMAL(18, 2);

-- 2. ORDERS: back up before cleaning
SELECT * INTO dbo.orders_backup FROM dbo.orders;

-- 3. ORDERS: remove exact duplicate rows
WITH d AS (
    SELECT *,
           ROW_NUMBER() OVER (
               PARTITION BY OrderID, CustomerID, OrderDate, ProductID,
                            Quantity, Discount, PaymentMethod, Status
               ORDER BY (SELECT NULL)
           ) AS rn
    FROM dbo.orders
)
DELETE FROM d WHERE rn > 1;

-- 4. ORDERS: check uniqueness (both numbers should match)
SELECT COUNT(*) AS TotalRows, COUNT(DISTINCT OrderID) AS UniqueOrders FROM dbo.orders;

-- 5. ORDERS: primary key and tidy discount
ALTER TABLE dbo.orders ALTER COLUMN OrderID INT NOT NULL;
ALTER TABLE dbo.orders ADD CONSTRAINT PK_orders PRIMARY KEY (OrderID);
ALTER TABLE dbo.orders ALTER COLUMN Discount DECIMAL(5, 2);

-- 6. ORDERS: isolate orders with a customer that does not exist (placeholder 999999)
SELECT o.*
INTO dbo.orders_orphans
FROM dbo.orders o
LEFT JOIN dbo.customers c ON o.CustomerID = c.CustomerID
WHERE c.CustomerID IS NULL;

DELETE FROM dbo.orders WHERE CustomerID = 999999;

-- 7. CUSTOMERS: primary key check, then link orders to customers and products
SELECT name FROM sys.key_constraints WHERE parent_object_id = OBJECT_ID('dbo.customers');

ALTER TABLE dbo.orders
ADD CONSTRAINT FK_orders_customers
FOREIGN KEY (CustomerID) REFERENCES dbo.customers(CustomerID);

ALTER TABLE dbo.orders
ADD CONSTRAINT FK_orders_products
FOREIGN KEY (ProductID) REFERENCES dbo.products(ProductID);

-- 8. PAYMENTS: save orphan payments, remove them, add keys
SELECT p.*
INTO dbo.payments_orphans
FROM dbo.payments p
LEFT JOIN dbo.orders o ON p.OrderID = o.OrderID
WHERE o.OrderID IS NULL;

DELETE p
FROM dbo.payments p
LEFT JOIN dbo.orders o ON p.OrderID = o.OrderID
WHERE o.OrderID IS NULL;

ALTER TABLE dbo.payments ALTER COLUMN PaymentID INT NOT NULL;
ALTER TABLE dbo.payments ALTER COLUMN OrderID INT NOT NULL;
ALTER TABLE dbo.payments ADD CONSTRAINT PK_payments PRIMARY KEY (PaymentID);
ALTER TABLE dbo.payments
ADD CONSTRAINT FK_payments_orders
FOREIGN KEY (OrderID) REFERENCES dbo.orders(OrderID);

-- 9. CUSTOMERS: standardize city names
UPDATE dbo.customers SET City = 'Mashhad' WHERE City = 'Mashad';
UPDATE dbo.customers SET City = 'Unknown' WHERE City IS NULL;

-- 10. ANALYSIS
-- Revenue share by city
SELECT c.City,
       SUM(o.Quantity * p.UnitPrice * (1 - o.Discount)) AS Revenue,
       CAST(100.0 * SUM(o.Quantity * p.UnitPrice * (1 - o.Discount))
            / SUM(SUM(o.Quantity * p.UnitPrice * (1 - o.Discount))) OVER () AS DECIMAL(5,1)) AS SharePct
FROM dbo.orders o
JOIN dbo.customers c ON o.CustomerID = c.CustomerID
JOIN dbo.products p ON o.ProductID = p.ProductID
GROUP BY c.City
ORDER BY Revenue DESC;

-- Revenue share by category
SELECT p.Category,
       SUM(o.Quantity * p.UnitPrice * (1 - o.Discount)) AS Revenue,
       CAST(100.0 * SUM(o.Quantity * p.UnitPrice * (1 - o.Discount))
            / SUM(SUM(o.Quantity * p.UnitPrice * (1 - o.Discount))) OVER () AS DECIMAL(5,1)) AS SharePct
FROM dbo.orders o
JOIN dbo.products p ON o.ProductID = p.ProductID
GROUP BY p.Category
ORDER BY Revenue DESC;

-- Order status breakdown
SELECT Status, COUNT(*) AS Orders,
       CAST(100.0 * COUNT(*) / SUM(COUNT(*)) OVER () AS DECIMAL(5,1)) AS Pct
FROM dbo.orders
GROUP BY Status;

-- Net revenue (completed orders only)
SELECT SUM(o.Quantity * p.UnitPrice * (1 - o.Discount)) AS NetRevenue
FROM dbo.orders o
JOIN dbo.products p ON o.ProductID = p.ProductID
WHERE o.Status = 'Completed';

-- Monthly orders
SELECT FORMAT(OrderDate, 'yyyy-MM') AS OrderMonth, COUNT(*) AS Orders
FROM dbo.orders
GROUP BY FORMAT(OrderDate, 'yyyy-MM')
ORDER BY OrderMonth;
