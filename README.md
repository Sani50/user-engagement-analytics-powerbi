NimbusAI Data Analyst Intern Assignment
My Complete Solution & Dashboard 
Hi 
This repository contains my full submission for the NimbusAI Data Analyst Intern Assignment. I had a lot of fun working with this dataset — even though it was intentionally messy (which made it more realistic and challenging!).
What I Delivered

Task 1: Clean, well-commented SQL queries (PostgreSQL)
Task 2: Robust MongoDB aggregation pipelines that handle messy data
Task 3: Deep data exploration, cleaning, and analysis in Python
Task 4: Interactive Power BI Dashboard (with slicers & insights)
Task 5: Ready 5-minute presentation video script

Key Challenges & How I Tackled Them
The data was beautifully messy on purpose:

Inconsistent field names in MongoDB (customer_id vs customerId vs userId vs userID)
Mixed timestamp formats and timezones
Simulated plan tiers using customer_id % 5
Missing values, duplicates, and orphan events

I created a clean normalization layer and built everything on top of a unified customer_id key. This was the most important decision — without it, joining SQL and MongoDB would have been painful.
My Favorite Part: The Power BI Dashboard
I’m really proud of the interactive Scatter Plot + Slicers. You can click any engagement segment or plan tier, and every visual updates instantly. It clearly shows that higher engagement strongly correlates with lower churn, and highlights the top 20 Free-tier users who are perfect upsell targets.
3 Key Insights I Found

Low Engagement users churn 17% more than High Engagement users (23.3% vs 19.9%).
There are 66 highly engaged Free-tier users whose activity level matches paid customers — huge upsell opportunity!
Churned customers have significantly lower NPS (5.02 vs 6.84), with “Not enough users” and “No longer needed” as top reasons.

Tech Stack I Used

SQL (PostgreSQL) – Core analysis & funnel queries
MongoDB – Event-level aggregations
Python (Pandas, NumPy, SciPy) – Data cleaning & statistical tests
Power BI – Interactive dashboard with slicers
Grok (by xAI) – As my intelligent pair programmer for debugging, optimization, and idea generation

queries.sql – All SQL queries
mongo_queries.js – MongoDB pipelines (with my improvements)
nimbus_merged_data.csv – Main dataset
NimbusAI_Retention_Dashboard.pbix – Power BI file (open in Power BI Desktop)
insights.md – Detailed analysis & recommendations
file.py – Python cleaning & analysis script

Final Thoughts
This assignment taught me how important it is to handle messy real-world data gracefully. I really enjoyed turning chaos into clear, actionable business insights.
I’m excited about the possibility of bringing this kind of analytical thinking to the NimbusAI team!
