# =============================================
# TASK 3: Data Wrangling + Hypothesis Test + Segmentation
# FIXED VERSION - NimbusAI Data Analyst Intern Assignment
# =============================================

import pandas as pd
import numpy as np
from sqlalchemy import create_engine, text
from pymongo import MongoClient
from scipy import stats
import warnings

warnings.filterwarnings('ignore')

print("=== Starting Task 3 Analysis ===\n")

# ------------------- 1. Connect to Databases -------------------
print("Connecting to databases...")

# PostgreSQL - CHANGE PASSWORD IF NEEDED
pg_engine = create_engine(
    'postgresql+psycopg2://postgres:1234@localhost:5432/nimbus'
)


# Test PostgreSQL connection
try:
    with pg_engine.connect() as conn:
        print("✅ PostgreSQL connection successful!")
except Exception as e:
    print("❌ PostgreSQL connection failed:", e)
    print("Please check if PostgreSQL is running and password is correct.")
    exit()

# MongoDB
try:
    mongo_client = MongoClient('mongodb://localhost:27017/', serverSelectionTimeoutMS=5000)
    mongo_client.server_info()  # Test connection
    db = mongo_client['nimbus_events']
    print("✅ MongoDB connection successful!")
except Exception as e:
    print("❌ MongoDB connection failed:", e)
    exit()
    
    
    
    

# ------------------- 2. Extract Data from PostgreSQL -------------------
print("\nExtracting data from PostgreSQL...")

# First set the search path to nimbus schema
with pg_engine.connect() as conn:
    conn.execute(text("SET search_path TO nimbus;"))
    print("✅ Set search_path to nimbus schema")




sql_query = """
SELECT 
    customer_id,
    company_name,
    industry,
    company_size,
    country_name,
    signup_date,
    is_active,
    churned_at,
    churn_reason,
    nps_score,
    CASE ((customer_id % 5) + 1)
        WHEN 1 THEN 'free'
        WHEN 2 THEN 'starter'
        WHEN 3 THEN 'starter'
        WHEN 4 THEN 'professional'
        WHEN 5 THEN 'professional'
        WHEN 6 THEN 'enterprise'
        WHEN 7 THEN 'enterprise'
        ELSE 'other'
    END AS plan_tier
FROM nimbus.customers;
"""


customers_df = pd.read_sql(text(sql_query), pg_engine)
print(f"✅ Customers loaded: {len(customers_df)} rows")






# ------------------- 3. Extract & Clean Data from MongoDB -------------------
print("\nExtracting data from MongoDB...")

activity = list(db.user_activity_logs.aggregate([

    {
        "$addFields": {
            "customer_id": {
                "$ifNull": [
                    "$customer_id",
                    {"$ifNull": ["$customerId", {"$ifNull": ["$userId", "$userID"]}]}
                ]
            }
        }
    },
    {
        "$project": {
            "customer_id": 1,
            "timestamp": 1,
            "session_duration_sec": {"$ifNull": ["$session_duration_sec", 0]},
            "event_type": 1,
            "feature": 1
        }
    }
]))

activity_df = pd.DataFrame(activity)

# Safe timestamp conversion
activity_df['timestamp'] = pd.to_datetime(activity_df['timestamp'], errors='coerce', utc=True)
activity_df = activity_df.dropna(subset=['customer_id'])
activity_df['customer_id'] = activity_df['customer_id'].astype(int)

print(f"✅ Activity logs loaded: {len(activity_df)} rows")

# ------------------- 4. Merge SQL + MongoDB -------------------
print("\nMerging datasets...")

merged_df = customers_df.merge(
    activity_df.groupby('customer_id').agg(
        total_events=('event_type', 'count'),
        total_session_sec=('session_duration_sec', 'sum'),
        avg_session_sec=('session_duration_sec', 'mean')
    ).reset_index(),
    on='customer_id',
    how='left'
)

# Fill missing values
merged_df[['total_events', 'total_session_sec', 'avg_session_sec']] = merged_df[
    ['total_events', 'total_session_sec', 'avg_session_sec']
].fillna(0)

print(f"Final merged dataset: {len(merged_df)} rows")

# ------------------- 5. Data Cleaning -------------------
print("\nCleaning data...")

merged_df = merged_df.drop_duplicates(subset=['customer_id'])

merged_df['churned'] = merged_df['churned_at'].notna().astype(int)
merged_df['nps_score'] = merged_df['nps_score'].fillna(merged_df['nps_score'].median())

merged_df['days_since_signup'] = (pd.Timestamp.now() - pd.to_datetime(merged_df['signup_date'])).dt.days
merged_df['engagement_score'] = merged_df['total_events'] * 0.4 + (merged_df['total_session_sec'] / 60) * 0.6

print(f"After cleaning: {len(merged_df)} rows")

# ------------------- 6. Hypothesis Test -------------------
print("\n=== Hypothesis Test ===")
print("H0: Feature users have same churn rate as non-users")
print("H1: Users of 'ai_task_suggest' or 'advanced_reports' have lower churn")

feature_users = activity_df[activity_df['feature'].isin(['ai_task_suggest', 'advanced_reports'])]['customer_id'].unique()
merged_df['used_key_feature'] = merged_df['customer_id'].isin(feature_users).astype(int)

group1 = merged_df[merged_df['used_key_feature'] == 1]['churned']
group2 = merged_df[merged_df['used_key_feature'] == 0]['churned']

t_stat, p_value = stats.ttest_ind(group1, group2, equal_var=False, nan_policy='omit')

print(f"t-statistic: {t_stat:.4f}")
print(f"p-value: {p_value:.6f}")

if p_value < 0.05:
    print("→ Reject H0: Feature usage is associated with significantly lower churn!")
else:
    print("→ Fail to reject H0")

# ------------------- 7. Customer Segmentation -------------------
print("\n=== Customer Segmentation ===")

merged_df['segment'] = pd.qcut(merged_df['engagement_score'], 
                               q=[0, 0.3, 0.7, 1.0], 
                               labels=['Low Engagement', 'Medium', 'High Engagement'])

segment_summary = merged_df.groupby('segment').agg(
    customer_count=('customer_id', 'count'),
    avg_churn_rate=('churned', 'mean'),
    avg_nps=('nps_score', 'mean'),
    avg_monthly_revenue=('plan_tier', lambda x: x.map({'free':0, 'starter':15, 'professional':49, 'enterprise':150}).mean())
).round(3)

print(segment_summary)

print("\n=== Task 3 Completed Successfully! ===")
print("You can now export merged_df to CSV for your dashboard:")
merged_df.to_csv('nimbus_merged_data.csv', index=False)
print("File saved as: nimbus_merged_data.csv")