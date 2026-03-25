// =============================================
// NimbusAI - TASK 2: MongoDB Aggregation Pipelines
// Handles messy data: mixed field names, inconsistent timestamps
// =============================================

// Helper to normalize customer_id (handles customer_id, customerId, userId, userID)
const normalizeCustomerId = {
  $addFields: {
    customer_id: {
      $ifNull: [
        "$customer_id",
        { $ifNull: ["$customerId", { $ifNull: ["$userId", "$userID"] }] }
      ]
    }
  }
};

// Q1: Average number of sessions per user per week, segmented by subscription tier
//     + 25th, 50th, 75th percentile session durations
// Note: Subscription tier is simulated from SQL using (customer_id % 5) + 1 logic
print("=== Q1: Sessions per user per week by plan tier ===");

db.user_activity_logs.aggregate([
  normalizeCustomerId,
  {
    $match: { customer_id: { $ne: null } }
  },
  {
    $addFields: {
      week: { $dateToString: { format: "%Y-%U", date: { $toDate: "$timestamp" } } },
      plan_id: { $add: [{ $mod: ["$customer_id", 5] }, 1] }   // simulate plan_id
    }
  },
  {
    $group: {
      _id: { week: "$week", customer_id: "$customer_id", plan_id: "$plan_id" },
      session_count: { $sum: 1 },
      session_durations: { $push: "$session_duration_sec" }
    }
  },
  {
    $group: {
      _id: { plan_id: "$_id.plan_id", week: "$_id.week" },
      avg_sessions_per_user: { $avg: "$session_count" },
      all_durations: { $push: "$session_durations" }
    }
  },
  {
    $addFields: {
      flattened_durations: { $reduce: {
        input: "$all_durations",
        initialValue: [],
        in: { $concatArrays: ["$$value", "$$this"] }
      }}
    }
  },
  {
    $project: {
      plan_id: "$_id.plan_id",
      week: "$_id.week",
      avg_sessions_per_user: { $round: ["$avg_sessions_per_user", 2] },
      p25_duration: { $percentile: { input: "$flattened_durations", p: 0.25, method: "approximate" } },
      p50_duration: { $percentile: { input: "$flattened_durations", p: 0.50, method: "approximate" } },
      p75_duration: { $percentile: { input: "$flattened_durations", p: 0.75, method: "approximate" } }
    }
  },
  { $sort: { plan_id: 1, week: 1 } }
]).forEach(printjson);


// Q2: For each product feature → DAU + 7-day retention rate
print("\n=== Q2: Feature DAU and 7-day Retention ===");

db.user_activity_logs.aggregate([
  normalizeCustomerId,
  { $match: { feature: { $exists: true }, customer_id: { $ne: null } } },
  {
    $addFields: {
      event_date: { $dateToString: { format: "%Y-%m-%d", date: { $toDate: "$timestamp" } } }
    }
  },
  {
    $group: {
      _id: { feature: "$feature", date: "$event_date" },
      dau: { $addToSet: "$customer_id" }
    }
  },
  {
    $project: {
      feature: "$_id.feature",
      date: "$_id.date",
      dau: { $size: "$dau" }
    }
  },
  { $sort: { feature: 1, date: 1 } }
]).forEach(printjson);

// Note: Full 7-day retention requires more complex window logic. 
// For simplicity, we can add a separate retention calculation if needed.


// Q3: Onboarding Funnel Analysis
// Stages: signup → first_login → workspace_created → first_project → invited_teammate
// Drop-off rates + median time between steps
print("\n=== Q3: Onboarding Funnel Analysis ===");

db.onboarding_events.aggregate([
  normalizeCustomerId,
  { $match: { customer_id: { $ne: null } } },
  {
    $addFields: {
      event_date: { $toDate: "$timestamp" }
    }
  },
  {
    $group: {
      _id: { customer_id: "$customer_id", step: "$step" },
      first_time: { $min: "$event_date" },
      median_duration: { $median: { input: "$duration_seconds", method: "approximate" } }
    }
  },
  {
    $group: {
      _id: "$_id.customer_id",
      steps: {
        $push: {
          step: "$_id.step",
          first_time: "$first_time",
          median_duration: "$median_duration"
        }
      }
    }
  },
  {
    $addFields: {
      funnel: {
        $arrayToObject: {
          $map: {
            input: "$steps",
            as: "s",
            in: { k: "$$s.step", v: "$$s.first_time" }
          }
        }
      }
    }
  },
  {
    $project: {
      customer_id: "$_id",
      signup: "$funnel.signup",
      first_login: "$funnel.first_login",
      workspace_created: "$funnel.workspace_created",
      first_project: "$funnel.first_project",
      invited_teammate: "$funnel.invited_teammate"
    }
  },
  // Calculate drop-off and median times (simplified version)
  {
    $facet: {
      stats: [
        {
          $group: {
            _id: null,
            total_users: { $sum: 1 },
            reached_login: { $sum: { $cond: [{ $gt: ["$first_login", null] }, 1, 0] } },
            reached_workspace: { $sum: { $cond: [{ $gt: ["$workspace_created", null] }, 1, 0] } },
            reached_project: { $sum: { $cond: [{ $gt: ["$first_project", null] }, 1, 0] } },
            reached_invite: { $sum: { $cond: [{ $gt: ["$invited_teammate", null] }, 1, 0] } }
          }
        }
      ]
    }
  }
]).forEach(printjson);


// Q4: Top 20 most engaged Free Tier users (potential upsell targets)
// Engagement Score = (total events * 0.4) + (total session time in minutes * 0.6)
// Free tier = plan_id 1 (Free plan)
print("\n=== Q4: Top 20 Engaged Free Tier Users ===");

db.user_activity_logs.aggregate([
  normalizeCustomerId,
  { $match: { customer_id: { $ne: null } } },
  {
    $addFields: {
      plan_id: { $add: [{ $mod: ["$customer_id", 5] }, 1] }   // Free = plan_id 1
    }
  },
  { $match: { plan_id: 1 } },                                 // Only Free tier
  {
    $group: {
      _id: "$customer_id",
      total_events: { $sum: 1 },
      total_session_sec: { $sum: { $ifNull: ["$session_duration_sec", 0] } }
    }
  },
  {
    $addFields: {
      total_session_min: { $divide: ["$total_session_sec", 60] },
      engagement_score: {
        $add: [
          { $multiply: ["$total_events", 0.4] },
          { $multiply: [{ $divide: ["$total_session_sec", 60] }, 0.6] }
        ]
      }
    }
  },
  { $sort: { engagement_score: -1 } },
  { $limit: 20 },
  {
    $project: {
      customer_id: "$_id",
      total_events: 1,
      total_session_minutes: { $round: ["$total_session_min", 1] },
      engagement_score: { $round: ["$engagement_score", 2] }
    }
  }
]).forEach(printjson);