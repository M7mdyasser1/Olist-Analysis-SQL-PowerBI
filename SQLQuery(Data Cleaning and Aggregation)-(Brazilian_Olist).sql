EXEC sp_help 'Customers_Data';
EXEC sp_help'Golocation_Data';
EXEC sp_help 'Order_Items_Data';
EXEC sp_help 'Order_Payments_Data';
EXEC sp_help 'Order_Reviews_Data';
EXEC sp_help 'Orders_Data';
EXEC sp_help 'Orders_Data';
EXEC sp_help 'Products_Data';
EXEC sp_help 'Sellers_Data';

---------------------------------------------------------
-------------------------------------------------------
-- 1. جدول العملاء (Customers_Data)
-------------------------------------------------------
-- حذف أي PK قديم لتجنب خطأ Msg 1779
IF EXISTS (SELECT * FROM sys.key_constraints WHERE type = 'PK' AND parent_object_id = OBJECT_ID('Customers_Data'))
BEGIN
    DECLARE @PK_Cust nvarchar(200) = (SELECT name FROM sys.key_constraints WHERE type = 'PK' AND parent_object_id = OBJECT_ID('Customers_Data'));
    EXEC('ALTER TABLE Customers_Data DROP CONSTRAINT ' + @PK_Cust);
END

ALTER TABLE Customers_Data ALTER COLUMN customer_id nvarchar(50) NOT NULL;
ALTER TABLE Customers_Data ADD CONSTRAINT PK_Customers PRIMARY KEY (customer_id);

-------------------------------------------------------
-- 2. جدول المنتجات (Products_Data)
-------------------------------------------------------
-- حل مشكلة الوزن والأبعاد (تغييرهم لـ int لاستيعاب القيم الكبيرة مثل 40425)
ALTER TABLE Products_Data ALTER COLUMN product_id nvarchar(50) NOT NULL;
ALTER TABLE Products_Data ALTER COLUMN product_weight_g int;
ALTER TABLE Products_Data ALTER COLUMN product_length_cm int;
ALTER TABLE Products_Data ALTER COLUMN product_height_cm int;
ALTER TABLE Products_Data ALTER COLUMN product_width_cm int;

IF NOT EXISTS (SELECT * FROM sys.key_constraints WHERE type = 'PK' AND parent_object_id = OBJECT_ID('Products_Data'))
    ALTER TABLE Products_Data ADD CONSTRAINT PK_Products PRIMARY KEY (product_id);

-------------------------------------------------------
-- 3. جدول التقييمات (Order_Reviews_Data)
-------------------------------------------------------
-- حل مشكلة Msg 1505 (التكرار): إذا كان هناك تكرار في review_id، سنستخدم PK مركب
ALTER TABLE Order_Reviews_Data ALTER COLUMN review_id nvarchar(50) NOT NULL;
ALTER TABLE Order_Reviews_Data ALTER COLUMN order_id nvarchar(50) NOT NULL;

-- إذا فشل الـ PK العادي بسبب التكرار، ندمج الـ order_id معه لضمان التفرد
IF NOT EXISTS (SELECT * FROM sys.key_constraints WHERE type = 'PK' AND parent_object_id = OBJECT_ID('Order_Reviews_Data'))
    ALTER TABLE Order_Reviews_Data ADD CONSTRAINT PK_Reviews PRIMARY KEY (review_id, order_id);

-------------------------------------------------------
-- 4. جدول تفاصيل الطلبات (Order_Items_Data)
-------------------------------------------------------
ALTER TABLE Order_Items_Data ALTER COLUMN order_id nvarchar(50) NOT NULL;
ALTER TABLE Order_Items_Data ALTER COLUMN order_item_id tinyint NOT NULL;

IF NOT EXISTS (SELECT * FROM sys.key_constraints WHERE type = 'PK' AND parent_object_id = OBJECT_ID('Order_Items_Data'))
    ALTER TABLE Order_Items_Data ADD CONSTRAINT PK_OrderItems PRIMARY KEY (order_id, order_item_id);

-------------------------------------------------------
-- 5. جدول الطلبات والبائعين (تعديل الأنواع فقط)
-------------------------------------------------------
ALTER TABLE Orders_Data ALTER COLUMN order_id nvarchar(50) NOT NULL;
ALTER TABLE Sellers_Data ALTER COLUMN seller_id nvarchar(50) NOT NULL;
---------------------------------------------------------------------------------------------------
-- لمعرفه قيم النل وتنظيفها 
-- كود سريع يوريك بس الصفوف اللي فيها أي خانة فاضية
SELECT * FROM Customers_Data
WHERE customer_id IS NULL
or customer_unique_id IS NULL
or customer_zip_code_prefix IS NULL
or customer_city IS NULL
or customer_state IS NULL;
----------------------------------------
SELECT * FROM Golocation_Data
WHERE geolocation_zip_code_prefix IS NULL
or geolocation_lat IS NULL
or geolocation_lng IS NULL
or geolocation_city IS NULL
or geolocation_state IS NULL;
-----------------------------------------
select* from Order_Items_Data
where order_id is null
or order_item_id is null
or product_id is null
or seller_id is null
or shipping_limit_date is null
or price is null
or freight_value is null
------------------------------------------
select * from Order_Payments_Data
where order_id is null
or payment_sequential is null
or payment_type is null
or payment_installments is null
or payment_value is null
------------------------------------------
select * from Order_Reviews_Data
where review_id is null
or order_id is null
or review_score is null
or review_comment_title is null
or review_comment_message is null
or review_creation_date is null
or review_creation_date is null
---------------------------------------------
select * from Orders_Data
where order_id is null
or customer_id is null
or order_status is null
or order_purchase_timestamp is null
or order_approved_at is null
or order_delivered_carrier_date is null
or order_delivered_customer_date is null
or order_estimated_delivery_date is null

-- هنا عنلت الكود ده علشان اطلع القيم الشاذه (outliers)
SELECT * FROM Orders_Data
WHERE order_status = 'delivered' 
  AND (
       order_approved_at IS NULL 
    OR order_delivered_carrier_date IS NULL 
    OR order_delivered_customer_date IS NULL
  );
  --- هنا بنشوف حجم الضرر
  SELECT 
    (SELECT COUNT(*) FROM Orders_Data WHERE order_status = 'delivered' AND (order_approved_at IS NULL OR order_delivered_carrier_date IS NULL OR order_delivered_customer_date IS NULL)) AS Broken_Delivered_Orders,
    COUNT(*) AS Total_Orders
FROM Orders_Data;

-- هنا همسحهم علشان عددهم قليل وكمان علشان اقدر بعد  كده احسب بدقه سرعه التوصيل ودقه التوصيل 
-- هل فعلا الشركه بتوفي بمواعيد بتاعتها 
DELETE FROM Orders_Data
WHERE order_status = 'delivered' 
  AND (
       order_approved_at IS NULL 
    OR order_delivered_carrier_date IS NULL 
    OR order_delivered_customer_date IS NULL
  );

---هنا زود عواميد علشان احسب وقت وصول الطلب و حاله الطلب للطلبات اللي وصلت بس 
-- 1. إضافة الأعمدة الجديدة للجدول
ALTER TABLE Orders_Data
ADD delivery_time_days INT,
    delivery_accuracy_days INT,
    delivery_status NVARCHAR(50);

-- 1. نملأ الفراغات بقيمة 0 للأعمدة الرقمية
UPDATE Orders_Data SET delivery_time_days = 0 WHERE delivery_time_days IS NULL;
UPDATE Orders_Data SET delivery_accuracy_days = 0 WHERE delivery_accuracy_days IS NULL;
UPDATE Orders_Data SET delivery_status = 'N/A' WHERE delivery_status IS NULL;

-- 2. دلوقتي تقدر تنفذ كود الـ ALTER بتاعك وأنت مطمن
ALTER TABLE Orders_Data ALTER COLUMN delivery_time_days INT NOT NULL;
ALTER TABLE Orders_Data ALTER COLUMN delivery_accuracy_days INT NOT NULL;
ALTER TABLE Orders_Data ALTER COLUMN delivery_status NVARCHAR(50) NOT NULL;


-- 2. ملء الأعمدة بالبيانات المحسوبة
UPDATE Orders_Data
SET 
    -- حساب سرعة التوصيل الفعلية
    delivery_time_days = DATEDIFF(day, order_purchase_timestamp, order_delivered_customer_date),
    
    -- حساب فرق الأيام بين المتوقع والفعلي
    delivery_accuracy_days = DATEDIFF(day, order_estimated_delivery_date, order_delivered_customer_date),
    
    -- تصنيف حالة الأوردر (متأخر أم في الموعد)
    delivery_status = CASE 
                        WHEN order_delivered_customer_date <= order_estimated_delivery_date THEN 'On Time/Early'
                        ELSE 'Late'
                      END
WHERE order_status = 'delivered'; -- بنحسب للأوردرات اللي وصلت بس

--بعدها نشوف البيانات اتحطط ولا لا 
select * from Orders_Data
----------------------------------------------------------
-- وهنا هنسيبها كولود عادي بس هنغيرها في powerbi
select * from product_category_name_translation
where column1 is null
or column2 is null
------------------------------------------------
select * from Sellers_Data
where seller_id is null
or seller_zip_code_prefix is null
or seller_city is null
or seller_state is null
------------------------------------------------
select seller_id ,count(*)
from Sellers_Data
group by seller_id
having count(*)>1;


---------------------------------------------------------
select product_id,count(*)
from Products_Data
GROUP BY product_id
HAVING COUNT(*) > 1;
-----------------------------------------------------------
--لمعرفه التكرار
SELECT customer_id, COUNT(*)
FROM Customers_Data
GROUP BY customer_id
HAVING COUNT(*) > 1;
----------------------------------------------
--لمعرفه التكرار
SELECT geolocation_zip_code_prefix, COUNT(*)
FROM Golocation_Data
GROUP BY geolocation_zip_code_prefix
HAVING COUNT(*) > 1;
-----------------------------------------------
----مافيش تكرارات في الجدول بتاع order items data
select order_id,order_item_id , count (*)
from Order_Items_Data
group by order_id,order_item_id
having count (*) >1;
-------------------------------------------
select order_id ,count(*)
from Order_Payments_Data
group by order_id 
having count(*) >1;
--عملنا الكود ده نشوف التكرار هل تكرار نافع ام ضار 
-- هنا باين ان الشخص الواحد دفع علي 3 مرات 
--- ناخد بالنا قبل منحذف التكرار 
SELECT * FROM Order_Payments_Data
WHERE order_id = '628287e102c84327f95402d4670434d2'; -- ده الأوردر اللي متكرر 3 مرات عندك
----------------------------------------------------
select review_id,order_id,count(*)
from Order_Reviews_Data
group by review_id,order_id
having count(*)>1;
---------------------------------
select order_id,customer_id,count(*)
from Orders_Data
group by order_id,customer_id
having count(*)>1;
----------------------
select column1,count(*)
from product_category_name_translation
group by column1
having count(*)>1;
---------------------------------------
-- "Geolocation_Cleaned" ده اسم الجدول الجديد اللي هيتخزن فيه البيانات
---- حذفنا التكرار وعملنا جدول واحد موثوق فيه نقدر تشتغل عليه علشان مش محتاك كل النقط دي انا محتاج نقطه واحده في الشارع
SELECT 
    geolocation_zip_code_prefix,
    AVG(geolocation_lat) AS latitude,
    AVG(geolocation_lng) AS longitude,
    MAX(geolocation_city) AS city,
    MAX(geolocation_state) AS state
INTO Geolocation_Cleaned -- السطر ده هو اللي بيصنع الجدول الجديد
FROM Golocation_Data
GROUP BY geolocation_zip_code_prefix;
-------------------------------------------
---نغير null في city , state
alter table Geolocation_Cleaned
alter column city nvarchar(100) not null
alter table Geolocation_Cleaned
alter column state nchar(2) not null

--------------------------------------------------
----بيوريني اول 100 من الجدول علشان اشوف تنسيق الجمل
SELECT DISTINCT TOP 100 customer_city 
FROM Customers_Data 
ORDER BY customer_city;
--------------------------------
SELECT DISTINCT TOP 100 city 
FROM Geolocation_Cleaned 
ORDER BY city;

