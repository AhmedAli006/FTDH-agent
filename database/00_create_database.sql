/*
FTDH Agent Demo Database
Run this first when you want a fresh SQL Server database for the demo.
*/

IF DB_ID(N'FTDH_Demo') IS NULL
BEGIN
    CREATE DATABASE FTDH_Demo;
END;
GO

USE FTDH_Demo;
GO

IF SCHEMA_ID(N'ftdh') IS NULL
BEGIN
    EXEC(N'CREATE SCHEMA ftdh AUTHORIZATION dbo;');
END;
GO
