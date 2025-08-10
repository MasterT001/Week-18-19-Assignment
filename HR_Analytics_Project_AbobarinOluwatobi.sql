-- ======================================
-- HR Data Project - SQL Setup and Import
-- ======================================

-- Step 1: Use (or create) the target database
USE HR_Analytics;  -- Replace with your actual DB name
GO

-- Step 2: Drop the table if it already exists (for re-imports/testing)
DROP TABLE IF EXISTS HR_Employees;
GO

-- Step 3: Create the HR_Employees table to match the CSV structure
CREATE TABLE HR_Employees (
    id VARCHAR(20),                     -- ID may include leading zeros or non-numeric chars
    first_name VARCHAR(50),
    last_name VARCHAR(50),
    birthdate DATE,
    gender VARCHAR(50),                -- Increased to handle longer values like "Non-Binary"
    race VARCHAR(50),
    department VARCHAR(100),
    jobtitle VARCHAR(100),
    location VARCHAR(100),
    hire_date DATE,
    termdate VARCHAR(50),              -- May contain text or blanks
    location_city VARCHAR(100),
    location_state VARCHAR(50)
);
GO

-- Step 4: Import data from the CSV file on Desktop
-- NOTE: Update path if needed, and make sure file is accessible by SQL Server
BULK INSERT HR_Employees
FROM 'C:\Users\USER\Desktop\HR_Data.csv'
WITH (
    FIRSTROW = 2,                     -- Skip header row
    FIELDTERMINATOR = ',',           -- CSV delimiter
    ROWTERMINATOR = '\n',
    CODEPAGE = '65001',              -- Supports UTF-8
    TABLOCK
);
GO

-- Step 5: Sample queries to validate and explore the data
-- --------------------------------------------

-- Check first 10 rows
SELECT TOP 10 * FROM HR_Employees;

-- Count total employees
SELECT COUNT(*) AS TotalEmployees FROM HR_Employees;

-- Count by gender
SELECT gender, COUNT(*) AS Count
FROM HR_Employees
GROUP BY gender;

-- Headcount by department
SELECT department, COUNT(*) AS Headcount
FROM HR_Employees
GROUP BY department
ORDER BY Headcount DESC;

-- Active employees (still employed)
SELECT COUNT(*) AS ActiveEmployees
FROM HR_Employees
WHERE termdate IS NULL OR termdate = '';

-- Hires by year
SELECT YEAR(hire_date) AS HireYear, COUNT(*) AS Hires
FROM HR_Employees
GROUP BY YEAR(hire_date)
ORDER BY HireYear;

-- ======================================
-- End of initial setup and basic analysis
-- ======================================


-- Check for missing or strange gender values
SELECT DISTINCT gender FROM HR_Employees;

-- Check for blank or weird birthdates
SELECT * FROM HR_Employees
WHERE birthdate IS NULL OR TRY_CAST(birthdate AS DATE) IS NULL;

-- Check for strange or empty termdate values
SELECT DISTINCT termdate FROM HR_Employees;

-- Check if any hire dates are in the future
SELECT * FROM HR_Employees
WHERE hire_date > GETDATE();

-- Check for strange department values
SELECT DISTINCT department FROM HR_Employees;




-- ==================================================
-- STEP 1: Clean the 'termdate' column
-- Goal: Convert '2029-10-29 06:09:38 UTC' → '2029-10-29'
-- ==================================================

UPDATE HR_Employees
SET termdate = TRY_CAST(LEFT(termdate, 10) AS DATE)
WHERE termdate IS NOT NULL
  AND ISDATE(LEFT(termdate, 10)) = 1;
GO

-- ==================================================
-- STEP 2: Add a 'Future_exit' column to flag employees
-- who have a future termination date
-- ==================================================

ALTER TABLE HR_Employees
ADD Future_exit BIT;
GO

-- ==================================================
-- STEP 3: Populate the 'Future_exit' column
-- Future_exit = 1 → termdate is in the future
-- Future_exit = 0 → already exited or still active
-- ==================================================

UPDATE HR_Employees
SET Future_exit = CASE
    WHEN termdate > GETDATE() THEN 1
    ELSE 0
END;
GO

-- ==================================================
-- STEP 4: Preview breakdown of 'Future_exit' column
-- ==================================================

SELECT Future_exit, COUNT(*) AS Count
FROM HR_Employees
GROUP BY Future_exit;
GO


-- Count employees who have exited (not null, not future exits)
SELECT COUNT(*) AS TotalExited
FROM HR_Employees
WHERE termdate IS NOT NULL
  AND termdate <= GETDATE()
  AND Future_exit = 0;

  -- Count employees who are still active (no termdate or future exit)
SELECT COUNT(*) AS ActiveEmployees
FROM HR_Employees
WHERE termdate IS NULL OR Future_exit = 1;

-- ====================================================
-- Turnover Rate = (Exited / (Exited + Active)) × 100
-- ====================================================
SELECT 
    CAST(Exited.TotalExited AS FLOAT) / 
    (Exited.TotalExited + Active.ActiveEmployees) AS TurnoverRate
FROM 
    -- Subquery to count exited employees
    (SELECT COUNT(*) AS TotalExited
     FROM HR_Employees
     WHERE termdate IS NOT NULL 
       AND termdate <= GETDATE()
       AND Future_exit = 0) AS Exited,

    -- Subquery to count active employees
    (SELECT COUNT(*) AS ActiveEmployees
     FROM HR_Employees
     WHERE termdate IS NULL OR Future_exit = 1) AS Active;


     SELECT 
    YEAR(termdate) AS ExitYear,
    COUNT(*) AS NumberExited
FROM HR_Employees
WHERE termdate IS NOT NULL
  AND termdate <= GETDATE()
  AND Future_exit = 0
GROUP BY YEAR(termdate)
ORDER BY ExitYear;

SELECT 
    department,
    COUNT(*) AS Exits
FROM HR_Employees
WHERE termdate IS NOT NULL
  AND termdate <= GETDATE()
  AND Future_exit = 0
GROUP BY department
ORDER BY Exits DESC;




-- Gender Diversity by Department (Active Employees Only)
SELECT 
    department,
    gender,
    COUNT(*) AS Count,
    COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (PARTITION BY department) AS DeptGenderRatio
FROM HR_Employees
WHERE termdate IS NULL OR Future_exit = 1
GROUP BY department, gender
ORDER BY department, DeptGenderRatio DESC;

select *
From HR_Employees

-- Calculate the average length of employment (in years) across all employees
SELECT 
    AVG(DATEDIFF(DAY, hire_date, 
        -- If termdate is NULL (i.e. still active), use today's date
        ISNULL(termdate, GETDATE())
    ) / 365.25) AS Avg_Years_of_Employment
FROM HR_Employees
WHERE hire_date IS NOT NULL;


-- Turnover rate per department
SELECT 
    department,
    COUNT(CASE 
              WHEN termdate IS NOT NULL 
                   AND TRY_CAST(termdate AS DATE) <= GETDATE() 
              THEN 1 
         END) * 1.0 / COUNT(*) * 100 AS turnover_rate_percent,
    COUNT(*) AS total_employees,
    COUNT(CASE 
              WHEN termdate IS NOT NULL 
                   AND TRY_CAST(termdate AS DATE) <= GETDATE() 
              THEN 1 
         END) AS total_exited
FROM HR_Employees
GROUP BY department
ORDER BY turnover_rate_percent DESC;


-- Step 1: Create tenure buckets with sort order
WITH TenureBuckets AS (
    SELECT 
        department,
        CASE 
            WHEN DATEDIFF(YEAR, hire_date, ISNULL(termdate, GETDATE())) < 1 THEN '0-1 years'
            WHEN DATEDIFF(YEAR, hire_date, ISNULL(termdate, GETDATE())) BETWEEN 1 AND 2 THEN '1-2 years'
            WHEN DATEDIFF(YEAR, hire_date, ISNULL(termdate, GETDATE())) BETWEEN 3 AND 5 THEN '3-5 years'
            WHEN DATEDIFF(YEAR, hire_date, ISNULL(termdate, GETDATE())) BETWEEN 6 AND 10 THEN '6-10 years'
            ELSE '10+ years'
        END AS TenureRange,
        CASE
            WHEN DATEDIFF(YEAR, hire_date, ISNULL(termdate, GETDATE())) < 1 THEN 1
            WHEN DATEDIFF(YEAR, hire_date, ISNULL(termdate, GETDATE())) BETWEEN 1 AND 2 THEN 2
            WHEN DATEDIFF(YEAR, hire_date, ISNULL(termdate, GETDATE())) BETWEEN 3 AND 5 THEN 3
            WHEN DATEDIFF(YEAR, hire_date, ISNULL(termdate, GETDATE())) BETWEEN 6 AND 10 THEN 4
            ELSE 5
        END AS SortOrder
    FROM HR_Employees
)

-- Step 2: Aggregate and sort by department and tenure order
SELECT 
    department,
    TenureRange,
    COUNT(*) AS EmployeeCount
FROM TenureBuckets
GROUP BY department, TenureRange, SortOrder
ORDER BY department, SortOrder;


SELECT COLUMN_NAME
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_NAME = 'HR_Employees';


CREATE VIEW vw_HRMaster AS
SELECT
    id,
    department,
    gender,
    hire_date,
    TRY_CAST(termdate AS DATE) AS termdate,
    
    -- Active/Exited Flags
    CASE 
        WHEN TRY_CAST(termdate AS DATE) IS NULL 
             OR TRY_CAST(termdate AS DATE) > GETDATE() 
             OR Future_exit = 1
        THEN 1 ELSE 0
    END AS ActiveFlag,

    CASE 
        WHEN TRY_CAST(termdate AS DATE) IS NULL 
             OR TRY_CAST(termdate AS DATE) > GETDATE() 
             OR Future_exit = 1
        THEN 'Active'
        ELSE 'Exited'
    END AS EmploymentStatus,

    -- Future Exit
    CASE 
        WHEN TRY_CAST(termdate AS DATE) > GETDATE() THEN 1
        ELSE 0
    END AS FutureExitFlag,

    -- Tenure in years
    DATEDIFF(DAY, hire_date, 
        CASE 
            WHEN TRY_CAST(termdate AS DATE) IS NOT NULL AND TRY_CAST(termdate AS DATE) <= GETDATE() 
            THEN TRY_CAST(termdate AS DATE) 
            ELSE GETDATE() 
        END
    ) / 365.25 AS YearsEmployed,

    -- Tenure Range
    CASE 
        WHEN DATEDIFF(YEAR, hire_date, ISNULL(TRY_CAST(termdate AS DATE), GETDATE())) < 1 THEN '0-1 years'
        WHEN DATEDIFF(YEAR, hire_date, ISNULL(TRY_CAST(termdate AS DATE), GETDATE())) BETWEEN 1 AND 2 THEN '1-2 years'
        WHEN DATEDIFF(YEAR, hire_date, ISNULL(TRY_CAST(termdate AS DATE), GETDATE())) BETWEEN 3 AND 5 THEN '3-5 years'
        WHEN DATEDIFF(YEAR, hire_date, ISNULL(TRY_CAST(termdate AS DATE), GETDATE())) BETWEEN 6 AND 10 THEN '6-10 years'
        ELSE '10+ years'
    END AS TenureRange,

    -- Tenure Range Sort Order
    CASE 
        WHEN DATEDIFF(YEAR, hire_date, ISNULL(TRY_CAST(termdate AS DATE), GETDATE())) < 1 THEN 1
        WHEN DATEDIFF(YEAR, hire_date, ISNULL(TRY_CAST(termdate AS DATE), GETDATE())) BETWEEN 1 AND 2 THEN 2
        WHEN DATEDIFF(YEAR, hire_date, ISNULL(TRY_CAST(termdate AS DATE), GETDATE())) BETWEEN 3 AND 5 THEN 3
        WHEN DATEDIFF(YEAR, hire_date, ISNULL(TRY_CAST(termdate AS DATE), GETDATE())) BETWEEN 6 AND 10 THEN 4
        ELSE 5
    END AS TenureSortOrder,

    -- Hire Year
    YEAR(hire_date) AS HireYear,

    -- Exit Year (only for exited employees)
    CASE 
        WHEN TRY_CAST(termdate AS DATE) IS NOT NULL 
             AND TRY_CAST(termdate AS DATE) <= GETDATE()
        THEN YEAR(termdate)
        ELSE NULL
    END AS ExitYear,

    -- Race and Location fields
    race,
    location,
    location_city,
    location_state,

    -- Age
    DATEDIFF(YEAR, birthdate, GETDATE()) AS Age,

    -- Age Group
    CASE 
        WHEN DATEDIFF(YEAR, birthdate, GETDATE()) < 25 THEN 'Under 25'
        WHEN DATEDIFF(YEAR, birthdate, GETDATE()) BETWEEN 25 AND 34 THEN '25-34'
        WHEN DATEDIFF(YEAR, birthdate, GETDATE()) BETWEEN 35 AND 44 THEN '35-44'
        WHEN DATEDIFF(YEAR, birthdate, GETDATE()) BETWEEN 45 AND 54 THEN '45-54'
        WHEN DATEDIFF(YEAR, birthdate, GETDATE()) BETWEEN 55 AND 64 THEN '55-64'
        ELSE '65+'
    END AS AgeGroup,

    -- Age Group Sort Order
    CASE 
        WHEN DATEDIFF(YEAR, birthdate, GETDATE()) < 25 THEN 1
        WHEN DATEDIFF(YEAR, birthdate, GETDATE()) BETWEEN 25 AND 34 THEN 2
        WHEN DATEDIFF(YEAR, birthdate, GETDATE()) BETWEEN 35 AND 44 THEN 3
        WHEN DATEDIFF(YEAR, birthdate, GETDATE()) BETWEEN 45 AND 54 THEN 4
        WHEN DATEDIFF(YEAR, birthdate, GETDATE()) BETWEEN 55 AND 64 THEN 5
        ELSE 6
    END AS AgeGroupSortOrder,

    -- Record Year
    YEAR(GETDATE()) AS RecordYear

FROM HR_Employees
WHERE hire_date IS NOT NULL;

