# FMCG Sales Analysis: SQL Server and Power BI

An end-to-end analytics project: importing raw sales files into SQL Server, cleaning and linking the data, answering business questions with SQL, and presenting the results in a Power BI dashboard.

![Dashboard](dashboard.png.png)
## Project goal

Understand where revenue comes from, which products sell the most, and how healthy order fulfilment is, using a relational database built from flat files.

## Tools

- **SQL Server Express** and **SQL Server Management Studio (SSMS)**: database, cleaning and analysis
- **Power BI Desktop**: data model, DAX measures and dashboard

## Data

Four spreadsheet files imported into SQL Server with the SSMS Import Flat File wizard. The raw files are not included in this repository.

| Table | Rows (after cleaning) | Description |
|---|---|---|
| `customers` | 10,000 | CustomerID, Age, City, SignupDate, CustomerSegment |
| `products` | 20 | ProductID, ProductName, Category, UnitPrice |
| `orders` | 49,970 | OrderID, CustomerID, OrderDate, ProductID, Quantity, Discount, PaymentMethod, Status |
| `payments` | 49,970 | PaymentID, OrderID, PaymentDate, PaymentStatus |

## Database design

```
customers (CustomerID, PK) ──< orders (OrderID, PK; CustomerID FK; ProductID FK) >── products (ProductID, PK)
                                  │
                                  └── payments (PaymentID, PK; OrderID FK)
```

Primary keys and foreign keys are enforced in SQL Server: `PK_orders`, `PK_payments`, `FK_orders_customers`, `FK_orders_products` and `FK_payments_orders`.

## Data cleaning log

| Issue found | How I found it | Action |
|---|---|---|
| Ages stored as `22.0`, so the import failed | Import wizard error message | Imported the Age column as `float` so the load would succeed |
| 99 orders with a blank Quantity | Import warning and `WHERE Quantity IS NULL` | Kept them; they count as zero in revenue calculations |
| Duplicate order rows (for example OrderID 500200 appeared twice with identical details) | Primary key violation and `COUNT(DISTINCT OrderID)` | Removed the extra copies with `ROW_NUMBER()`, then added the primary key |
| 30 orders with the placeholder CustomerID `999999`, which matches no customer | Foreign key conflict and a `LEFT JOIN ... IS NULL` check | Copied them to `orders_orphans`, removed them from `orders`, then added the foreign key |
| 30 payments belonging to those orders | The same orphan check on `payments` | Removed them from `payments` so the foreign key could be enforced |
| City spelled `Mashad` (40 customers) | `GROUP BY City` | Standardized to `Mashhad` |
| 119 customers with no city | `WHERE City IS NULL` | Labeled `Unknown` |
| Float rounding noise in Discount (for example 0.100000001490116) | Query results | Converted Discount to `DECIMAL(5,2)` and UnitPrice to `DECIMAL(18,2)` |

A backup copy of the orders table was saved as `orders_backup` before any rows were deleted.

## Dashboard KPIs

| KPI | Value |
|---|---|
| Total Revenue | 3.49M |
| Total Orders | 49,970 |
| Active Customers | 9,939 |
| Average Order Value | 69.93 |

Revenue is **gross**: it includes cancelled and returned orders.

## Key insights

1. **Tehran generates 27.6% of revenue**, more than twice the second city, Mashhad (12.6%).
2. **Revenue is concentrated in a few cities:** Tehran, Mashhad and Karaj together produce about 50% of revenue.
3. **Accessories has the most orders, but Electronics earns the most revenue.**
   - By number of orders, Accessories leads narrowly with 36.96% of orders, against 36.09% for Electronics.
   - By revenue, Electronics is far ahead of every other category and earns roughly half of all revenue.
   - Accessories sells in similar volume but earns much less, which suggests lower-priced items. Electronics products carry higher unit prices.
4. **Order fulfilment is healthy:** 92.0% of orders are completed, 4.9% are cancelled and 3.1% are returned. Cancellations are the biggest leak.
5. **Data quality:** 1.3% of revenue comes from customers with an unknown city, so capturing location at signup would improve regional analysis.

## Key SQL queries

Revenue share by city:

```sql
SELECT c.City,
       SUM(o.Quantity * p.UnitPrice * (1 - o.Discount)) AS Revenue,
       CAST(100.0 * SUM(o.Quantity * p.UnitPrice * (1 - o.Discount))
            / SUM(SUM(o.Quantity * p.UnitPrice * (1 - o.Discount))) OVER () AS DECIMAL(5,1)) AS SharePct
FROM dbo.orders o
JOIN dbo.customers c ON o.CustomerID = c.CustomerID
JOIN dbo.products p ON o.ProductID = p.ProductID
GROUP BY c.City
ORDER BY Revenue DESC;
```

Order status breakdown:

```sql
SELECT Status, COUNT(*) AS Orders,
       CAST(100.0 * COUNT(*) / SUM(COUNT(*)) OVER () AS DECIMAL(5,1)) AS Pct
FROM dbo.orders
GROUP BY Status;
```

Revenue share by category:

```sql
SELECT p.Category,
       SUM(o.Quantity * p.UnitPrice * (1 - o.Discount)) AS Revenue,
       CAST(100.0 * SUM(o.Quantity * p.UnitPrice * (1 - o.Discount))
            / SUM(SUM(o.Quantity * p.UnitPrice * (1 - o.Discount))) OVER () AS DECIMAL(5,1)) AS SharePct
FROM dbo.orders o
JOIN dbo.products p ON o.ProductID = p.ProductID
GROUP BY p.Category
ORDER BY Revenue DESC;
```

The full script (cleaning, keys and analysis) is in [`fmcg_analysis.sql`](fmcg_analysis.sql).

## Power BI dashboard

- **KPI cards:** Total Revenue, Total Orders, Active Customers, Average Order Value
- **Charts:** revenue by city, revenue by category, revenue by year and month, total orders by category
- **Slicers:** customer segment and order status

DAX measures used:

```
Revenue = SUMX(orders, orders[Quantity] * RELATED(products[UnitPrice]) * (1 - orders[Discount]))
Total Orders = DISTINCTCOUNT(orders[OrderID])
Active Customers = DISTINCTCOUNT(orders[CustomerID])
Average Order Value = DIVIDE([Revenue], [Total Orders], 0)
```

## What I would do next

- Investigate the sharp drop in monthly revenue around the start of 2026, to see whether the final months are incomplete or the decline is real
- Add a net revenue measure that counts only completed orders
- Compare payment status with order status to find mismatches, such as returned orders with failed payments
- Analyze revenue by customer segment and age group
- Identify customers who have not ordered recently
- Ask the data owner about the 99 orders with a missing Quantity

## How to reproduce

1. Create a database in SQL Server and import the four files with the Import Flat File wizard.
2. Run `fmcg_analysis.sql` step by step in SSMS.
3. In Power BI Desktop, connect to the database (Get data, SQL Server) and load `customers`, `orders`, `products` and `payments`.
4. Create the relationships and the DAX measures above.
