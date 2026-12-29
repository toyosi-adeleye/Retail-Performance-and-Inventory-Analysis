-- RETAIL PERFORMANCE & OPERATIONS INTELLIGENCE

SELECT * FROM sales_clean;

SELECT * FROM inventory_clean;

-- 01) EXECUTIVE KPI SUMMARY

SELECT
    SUM(TRY_CAST(Sales_Amount AS DECIMAL(28,2))) AS Total_Net_Sales,
    SUM(TRY_CAST(COGS AS DECIMAL(28,2))) AS Total_Net_COGS,
    SUM(TRY_CAST(Sales_Amount AS DECIMAL(28,2)))
    - SUM(TRY_CAST(COGS AS DECIMAL(28,2))) AS Total_Gross_Profit,

    CAST(100.0 *(SUM(TRY_CAST(Sales_Amount AS DECIMAL(28,2))) - SUM(TRY_CAST(COGS AS DECIMAL(28,2))))
        / NULLIF(SUM(TRY_CAST(Sales_Amount AS DECIMAL(28,2))), 0) AS DECIMAL(10,2)) AS Gross_Margin_Pct,

    SUM(TRY_CAST(Qty_Sold AS DECIMAL(28,2))) AS Net_Quantity_Sold,
    COUNT(*) AS Total_Sales_Records,

    SUM(CASE WHEN LTRIM(RTRIM([Is_Return])) = '1' THEN 1 ELSE 0 END) AS Return_Records,
    CAST(100.0 * SUM(CASE WHEN LTRIM(RTRIM([Is_Return])) = '1' THEN 1 ELSE 0 END)
        / NULLIF(COUNT(*), 0) AS DECIMAL(10,2)) AS Return_Record_Pct,

    SUM(CASE WHEN LTRIM(RTRIM([Is_Return])) = '0' THEN TRY_CAST(Sales_Amount AS DECIMAL(28,2)) ELSE 0
    END) AS Sales_Before_Returns,

    ABS(SUM(CASE WHEN LTRIM(RTRIM([Is_Return])) = '1' THEN TRY_CAST(Sales_Amount AS DECIMAL(28,2)) ELSE 0
    END)) AS Total_Return_Value,

    COUNT(DISTINCT Product_No) AS Unique_Products,
    COUNT(DISTINCT Store) AS Unique_Stores,
    COUNT(DISTINCT Sales_Channel) AS Unique_Sales_Channels

FROM dbo.sales_clean;

-- 02) Analysis For Sales Performance
SELECT
        Is_Return,
        Sales_Type,
        COUNT(*) AS Sales_Record,
        SUM(Qty_Sold) AS Total_Quantity,
        SUM(Sales_Amount) AS Total_Sales_Value,
        SUM(COGS) AS Total_COGS,
        SUM(Number_of_Transactions) AS Total_Transactions

FROM sales_clean
GROUP BY  Is_Return,
          Sales_Type
ORDER BY Total_Sales_Value DESC;


-- 03) Analysis For Monthly Sales Performance
WITH Monthly_Sales AS(
SELECT
        DATEFROMPARTS(
            YEAR(Transaction_Date),
            MONTH(Transaction_Date),1) AS Sales_Month,

        SUM(Sales_Amount) AS Recorded_Net_Sales,
        SUM(COGS) AS Recorded_COGS,
        SUM(Qty_Sold) AS Net_Quantity,
        COUNT(*) AS Sales_Records

FROM dbo.sales_clean
WHERE Transaction_Date IS NOT NULL
GROUP BY DATEFROMPARTS(
            YEAR(Transaction_Date),
            MONTH(Transaction_Date),1)),

Monthly_Comparison AS(
    SELECT
        Sales_Month,
        Recorded_Net_Sales,
        Recorded_COGS,
        Net_Quantity,
        Sales_Records,

        LAG(Recorded_Net_Sales) OVER(ORDER BY Sales_Month) AS Previous_Monthly_Sales

FROM Monthly_Sales
)
SELECT
    Sales_Month,
    Recorded_Net_Sales,
    Recorded_COGS,
    Net_Quantity,
    Sales_Records,
    Previous_Monthly_Sales,

    Recorded_Net_Sales - Previous_Monthly_Sales AS Month_Over_Month_Change,

    CAST(100.0 * (Recorded_Net_Sales - Previous_Monthly_Sales)
        / NULLIF(ABS(Previous_Monthly_Sales), 0) AS DECIMAL(10,2)) AS Month_Over_Month_Change_Pct

FROM Monthly_Comparison
ORDER BY Sales_Month;

-- 04) Analysis For Product Profitability
WITH Product_Performance AS(
SELECT
        Product_No,
        Product_Division,

        SUM(Sales_Amount) AS Recorded_Sales,
        SUM(COGS) AS Recorded_COGS,
        SUM(Qty_Sold) AS Net_Quantity,
        COUNT(*) AS Sales_Record,
        SUM(Sales_Amount) - SUM(COGS) AS Gross_Profit

FROM sales_clean
WHERE Product_No IS NOT NULL
GROUP BY Product_No,
         Product_Division
)
SELECT  
        Product_No,
        Product_Division,
        Recorded_Sales,
        Recorded_COGS,
        Net_Quantity,
        Sales_Record,
        Gross_Profit,

    CAST(100* Gross_Profit / NULLIF(Recorded_Sales,0) AS DECIMAL(10,2)) AS Gross_Profit_Margin_Pct,

    RANK() OVER(ORDER BY Gross_Profit DESC) AS Profit_Rank
    
FROM Product_Performance
ORDER BY Gross_Profit DESC;

-- 05) ABC Product Analysis
-- Based on Product Sales from Non-Refund Records
WITH Product_Sales AS(
SELECT
        Product_No,
        MAX(Product_Description) AS Product_Description,
        Max(Product_Category) AS Product_Category,

        SUM(Sales_Amount) AS Recorded_Sales,
        SUM(Qty_Sold) AS Recorded_Quantity_Sold,
        COUNT(*) AS Sales_Records
FROM sales_clean
WHERE LTRIM(RTRIM(Is_Return)) = '0'
    AND Product_No IS NOT NULL

GROUP BY Product_No
),
Product_Contribution AS(
SELECT
    Product_No,
    Product_Description,
    Product_Category,
    Recorded_Sales,
    Recorded_Quantity_Sold,
    Sales_Records,

    SUM(Recorded_Sales) OVER() AS Total_Recorded_Sales,
    SUM(Recorded_Sales) OVER(ORDER BY Recorded_Sales DESC, Product_No
                             ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS Cumulative_Sales
FROM Product_Sales
),
ABC_Classification AS(
SELECT
        Product_No,
        Product_Description,
        Product_Category,
        Recorded_Sales,
        Recorded_Quantity_Sold,
        Sales_Records,
        Total_Recorded_Sales,
        Cumulative_Sales,

    CAST(100* Recorded_Sales/ NULLIF(Total_Recorded_Sales,0) AS DECIMAL(10,2)) AS Sales_Contribution_Pct,
    CAST(100* Cumulative_Sales/ NULLIF(Total_Recorded_Sales,0) AS DECIMAL(10,2)) AS Cumulative_Sales_Pct
FROM Product_Contribution
)
SELECT
        Product_No,
        Product_Description,
        Product_Category,
        Recorded_Sales,
        Recorded_Quantity_Sold,
        Sales_Records,
        Total_Recorded_Sales,
        Cumulative_Sales,
        Sales_Contribution_Pct,
        Cumulative_Sales_Pct,

        CASE
            WHEN Cumulative_Sales_Pct <= 80 THEN 'A'
            WHEN Cumulative_Sales_Pct <= 95 THEN 'B'
            ELSE 'C'
            END AS ABC_Class

FROM ABC_Classification
ORDER BY
    Recorded_Sales DESC,
    Product_No;

-- 06) Analysis For Return Impact & Sales_Type
SELECT
        Sales_Type,
        Is_Return,

        COUNT(*) AS Sales_Record,
        SUM(Qty_Sold) Recorded_Quantity,
        SUM(Sales_Amount) AS Sales_Value,
        SUM(COGS) AS Recorded_COGS,
        SUM(Number_of_Transactions) AS Reported_Transactions

FROM sales_clean
GROUP BY Sales_Type,
         Is_Return
ORDER BY Sales_Type,
         Is_Return

-- 07) Analysis on Return Rate By Pricing Strategy
WITH Return_Analysis AS (
SELECT
        Sales_Type,
--       COUNT(*) AS Sales_Records,
        SUM(CASE WHEN LTRIM(RTRIM(Is_Return)) ='0' THEN 1 ELSE 0 END) AS Non_Return_Records,
        SUM(CASE WHEN LTRIM(RTRIM(Is_Return)) ='1' THEN 1 ELSE 0 END) AS Return_Records,
        SUM(CASE WHEN LTRIM(RTRIM(Is_Return)) ='0' THEN Qty_Sold ELSE 0 END) AS Quantity_Sold,
        SUM(CASE WHEN LTRIM(RTRIM(Is_Return)) ='1' THEN ABS(Qty_Sold) ELSE 0 END) AS Quantity_Returned,
        SUM(CASE WHEN LTRIM(RTRIM(Is_Return)) ='0' THEN Sales_Amount ELSE 0 END) AS Sales_Before_Returns,
        SUM(CASE WHEN LTRIM(RTRIM(Is_Return)) ='1' THEN 1 ELSE 0 END) AS Sales_After_Returns,
        SUM(Sales_Amount) AS Recorded_Net_Sales

FROM sales_clean
GROUP BY Sales_Type
)
SELECT
        Sales_Type,
--       COUNT(*) AS Sales_Records,
        Non_Return_Records,
        Return_Records,
        CAST(100* Return_Records / NULLIF(Non_Return_Records + Return_Records,0) AS DECIMAL(10,2)) AS Return_Record_Rate_Pct,
        Quantity_Sold,
        Quantity_Returned,
        CAST(100* Quantity_Returned / NULLIF(Quantity_Sold + Quantity_Returned,0) AS DECIMAL(10,2)) AS Quantity_Returned_Rate_Pct,
        Sales_Before_Returns,
        Sales_After_Returns,
        CAST(100* Sales_After_Returns / NULLIF(Sales_Before_Returns + Sales_After_Returns,0) AS DECIMAL(10,2)) AS Quantity_Returned_Rate_Pct,
        Recorded_Net_Sales

FROM Return_Analysis
GROUP BY Sales_Type,
         Non_Return_Records,
         Return_Records,
         Quantity_Sold,
         Quantity_Returned,
         Sales_Before_Returns,
         Sales_After_Returns,
         Recorded_Net_Sales
ORDER BY Return_Record_Rate_Pct;

SELECT * FROM inventory_clean

-- 08) Analysis For Inventory Exposure & Stock Efficiency
SELECT
        Product_Division,
        COUNT(DISTINCT(Product_No)) AS Unique_Product,
        SUM(TRY_CAST(Qty_On_Hand AS DECIMAL(18,2))) AS Total_Stock_On_Hand,
        SUM(TRY_CAST(Cost_of_Stocks AS DECIMAL(18,2))) AS Total_Inventory_Cost,
        SUM(TRY_CAST(Stock_Selling_Amount AS DECIMAL(18,2))) AS Stock_Selling_Value

FROM inventory_clean
GROUP BY Product_Division
ORDER BY Total_Inventory_Cost DESC;

-- 09) Analysis For Inventory Stock Status by Product Division
SELECT
        Product_Division,
        Stock_Status,
        COUNT(*) AS Inventory_Records,
        COUNT(DISTINCT(Product_No)) AS Unique_Product,
        SUM(TRY_CAST(Qty_On_Hand AS DECIMAL(18,2))) AS Total_Stock_On_Hand,
        SUM(TRY_CAST(Cost_of_Stocks AS DECIMAL(18,2))) AS Total_Inventory_Cost,
        SUM(TRY_CAST(Stock_Selling_Amount AS DECIMAL(18,2))) AS Stock_Selling_Value

FROM inventory_clean
GROUP BY Product_Division,
         Stock_Status
ORDER BY Total_Inventory_Cost DESC;


-- 10) Analysi Product Distribution Across Stores
SELECT
    Product_No,
    COUNT(*) AS Inventory_Records,
    COUNT(DISTINCT Store) AS Store_Count,
    COUNT(DISTINCT Store_Type) AS Store_Type_Count,
    COUNT(DISTINCT Sales_Channel) AS Sales_Channel_Count,
    COUNT(DISTINCT Stock_Status) AS Stock_Status_Count

FROM dbo.inventory_clean
GROUP BY Product_No
HAVING COUNT(*) > 1
ORDER BY Inventory_Records DESC;


-- 11) Analysis For Store & Channel Performance
WITH Store_Channel_Performance AS(
SELECT
        Store,
        Sales_Channel,
        COUNT(*) AS Sales_Records,

        SUM(CASE WHEN LTRIM(RTRIM([Is_Return])) = '1' THEN 1 ELSE 0 END) AS Return_Records,
        SUM(CASE WHEN LTRIM(RTRIM([Is_Return])) = '0' THEN 1 ELSE 0 END) AS Non_Return_Records,

        SUM(TRY_CAST(Number_of_Transactions AS DECIMAL(18,2))) AS Total_Transactions,
        SUM(TRY_CAST(Qty_Sold AS DECIMAL(18,2))) AS Net_Quantity_Sold,
        SUM(CASE WHEN LTRIM(RTRIM([Is_Return])) = '0' THEN TRY_CAST(Sales_Amount AS DECIMAL(18,2)) ELSE 0
        END) AS Sales_Before_Returns,
        SUM(CASE WHEN LTRIM(RTRIM([Is_Return])) = '1' THEN TRY_CAST(Sales_Amount AS DECIMAL(18,2)) ELSE 0
        END) AS Signed_Return_Value,
        SUM(TRY_CAST(Sales_Amount AS DECIMAL(18,2))) AS Net_Sales,
        SUM(TRY_CAST(COGS AS DECIMAL(18,2))) AS Net_COGS,
        SUM(TRY_CAST(Sales_Amount AS DECIMAL(18,2))) - SUM(TRY_CAST(COGS AS DECIMAL(18,2))) AS Gross_Profit

FROM dbo.sales_clean
GROUP BY
        Store,
        Sales_Channel
)
SELECT
    Store,
    Sales_Channel,
    Sales_Records,
    Non_Return_Records,
    Return_Records,

    CAST(100.0 * Return_Records / NULLIF(Sales_Records, 0) AS DECIMAL(10,2)) AS Return_Record_Rate_Pct,

    Total_Transactions,
    Net_Quantity_Sold,
    Sales_Before_Returns,
    ABS(Signed_Return_Value) AS Return_Value,
    Net_Sales,
    Net_COGS,
    Gross_Profit,

    CAST(100.0 * Gross_Profit / NULLIF(Net_Sales, 0)AS DECIMAL(10,2)) AS Gross_Margin_Pct,

    CAST(100.0 * ABS(Signed_Return_Value) / NULLIF(Sales_Before_Returns + Signed_Return_Value, 0)AS DECIMAL(10,2)) AS Return_Value_Rate_Pct,

    CAST(Net_Sales / NULLIF(Total_Transactions, 0) AS DECIMAL(18,2)) AS Net_Sales_Per_Transaction,

    ROW_NUMBER() OVER(ORDER BY Net_Sales DESC) AS Sales_Rank,
    ROW_NUMBER() OVER(ORDER BY Gross_Profit DESC) AS Profit_Rank

FROM Store_Channel_Performance
ORDER BY Net_Sales DESC;

-- 12) Analysis For Inventory vs Sales Performance
WITH Inventory_Performance AS(
SELECT
        Product_No,
        Store,
        Sales_Channel,
        MAX(Product_Division) AS Product_Division,
        MAX(Product_Category) AS Product_Category,

        COUNT(*) AS Inventory_Records,
        COUNT(DISTINCT Stock_Status) AS Stock_Status_Count,
        COUNT(DISTINCT Start_Date) AS Start_Date_Count,
        COUNT(DISTINCT End_Date) AS End_Date_Count,

        SUM(TRY_CAST(Qty_On_Hand AS DECIMAL(18,2))) AS Inventory_Units,
        SUM(TRY_CAST(Cost_of_Stocks AS DECIMAL(18,2))) AS Inventory_Cost,
        SUM(TRY_CAST(Stock_Selling_Amount AS DECIMAL(18,2))) AS Inventory_Retail_Value

FROM dbo.inventory_clean
GROUP BY
        Product_No,
        Store,
        Sales_Channel
),
Sales_Performance AS(
SELECT
        Product_No,
        Store,
        Sales_Channel,

        MAX(Product_Description) AS Product_Description,
        COUNT(*) AS Sales_Records,
        SUM(CASE WHEN LTRIM(RTRIM([Is_Return])) = '1' THEN 1 ELSE 0 END) AS Return_Records,
        SUM(Qty_Sold) AS Net_Quantity_Sold,
        SUM(Sales_Amount) AS Net_Sales,
        SUM(COGS) AS Net_COGS,
        SUM(Sales_Amount) - SUM(COGS) AS Gross_Profit

FROM dbo.sales_clean
GROUP BY
        Product_No,
        Store,
        Sales_Channel
)
SELECT
    COALESCE(I.Product_No, S.Product_No) AS Product_No,
    COALESCE(I.Store, S.Store) AS Store,
    COALESCE(
        I.Sales_Channel,
        S.Sales_Channel
    ) AS Sales_Channel,

    I.Product_Division,
    I.Product_Category,
    S.Product_Description,

    ISNULL(I.Inventory_Records, 0) AS Inventory_Records,
    ISNULL(I.Stock_Status_Count, 0) AS Stock_Status_Count,
    ISNULL(I.Start_Date_Count, 0) AS Start_Date_Count,
    ISNULL(I.End_Date_Count, 0) AS End_Date_Count,
    ISNULL(I.Inventory_Units, 0) AS Inventory_Units,
    ISNULL(I.Inventory_Cost, 0) AS Inventory_Cost,
    ISNULL(I.Inventory_Retail_Value, 0) AS Inventory_Retail_Value,
    ISNULL(S.Sales_Records, 0) AS Sales_Records,
    ISNULL(S.Return_Records, 0) AS Return_Records,
    ISNULL(S.Net_Quantity_Sold, 0) AS Net_Quantity_Sold,
    ISNULL(S.Net_Sales, 0) AS Net_Sales,
    ISNULL(S.Net_COGS, 0) AS Net_COGS,
    ISNULL(S.Gross_Profit, 0) AS Gross_Profit,

    CAST(100.0 * S.Gross_Profit / NULLIF(S.Net_Sales, 0) AS DECIMAL(10,2)) AS Gross_Margin_Pct,
    CAST(I.Inventory_Units / NULLIF(S.Net_Quantity_Sold, 0) AS DECIMAL(18,2)) AS Inventory_to_Net_Sales_Units_Ratio,
    CAST(100.0 * I.Inventory_Retail_Value / NULLIF(S.Net_Sales, 0) AS DECIMAL(10,2)) AS Inventory_Retail_Value_to_Sales_Pct

FROM Inventory_Performance I
FULL OUTER JOIN Sales_Performance S
ON I.Product_No = S.Product_No
    AND ISNULL(I.Store, '') = ISNULL(S.Store, '')
    AND ISNULL(I.Sales_Channel, '') =
        ISNULL(S.Sales_Channel, '')
ORDER BY
    Inventory_Cost DESC;




        


        


