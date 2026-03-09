from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel
from typing import List, Dict, Any, Optional
from datetime import date, datetime
from ..services.database import get_db_connection
import pandas as pd

router = APIRouter()

class RecruitmentFunnelResponse(BaseModel):
    """招聘漏斗分析响应"""
    stage: str
    count: int
    conversion_rate: float

class ChannelEffectivenessResponse(BaseModel):
    """渠道效果分析响应"""
    channel: str
    applicants: int
    interviews: int
    hires: int
    cost_per_hire: float
    roi: float

class RetentionAnalysisResponse(BaseModel):
    """留存分析响应"""
    month: str
    hire_count: int
    retained_30d: int
    retained_90d: int
    retention_rate_30d: float
    retention_rate_90d: float

@router.get("/funnel", response_model=List[RecruitmentFunnelResponse])
async def get_recruitment_funnel(
    start_date: Optional[date] = Query(None, description="开始日期"),
    end_date: Optional[date] = Query(None, description="结束日期"),
    region: Optional[str] = Query(None, description="地区")
):
    """
    获取招聘漏斗分析数据
    展示从简历投递到入职的各阶段转化率
    """
    try:
        conn = get_db_connection()
        
        where_conditions = []
        params = []
        
        if start_date:
            where_conditions.append("apply_date >= %s")
            params.append(start_date)
        if end_date:
            where_conditions.append("apply_date <= %s")
            params.append(end_date)
        if region:
            where_conditions.append("region = %s")
            params.append(region)
        
        where_clause = "WHERE " + " AND ".join(where_conditions) if where_conditions else ""
        
        query = f"""
            WITH funnel_data AS (
                SELECT 
                    COUNT(*) as total_applicants,
                    SUM(CASE WHEN interview_status = 'completed' THEN 1 ELSE 0 END) as completed_interviews,
                    SUM(CASE WHEN offer_status = 'accepted' THEN 1 ELSE 0 END) as accepted_offers,
                    SUM(CASE WHEN onboard_status = 'completed' THEN 1 ELSE 0 END) as onboarded
                FROM recruitment_applications
                {where_clause}
            )
            SELECT * FROM funnel_data
        """
        
        df = pd.read_sql(query, conn, params=params)
        conn.close()
        
        if len(df) == 0:
            return []
        
        total = df['total_applicants'].iloc[0]
        
        funnel = [
            {
                "stage": "简历投递",
                "count": int(total),
                "conversion_rate": 100.0
            },
            {
                "stage": "面试完成",
                "count": int(df['completed_interviews'].iloc[0]),
                "conversion_rate": round(df['completed_interviews'].iloc[0] / total * 100, 2) if total > 0 else 0
            },
            {
                "stage": "Offer接受",
                "count": int(df['accepted_offers'].iloc[0]),
                "conversion_rate": round(df['accepted_offers'].iloc[0] / total * 100, 2) if total > 0 else 0
            },
            {
                "stage": "成功入职",
                "count": int(df['onboarded'].iloc[0]),
                "conversion_rate": round(df['onboarded'].iloc[0] / total * 100, 2) if total > 0 else 0
            }
        ]
        
        return funnel
        
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"获取招聘漏斗数据失败: {str(e)}")

@router.get("/channel-effectiveness", response_model=List[ChannelEffectivenessResponse])
async def get_channel_effectiveness(
    start_date: Optional[date] = Query(None, description="开始日期"),
    end_date: Optional[date] = Query(None, description="结束日期")
):
    """
    获取各招聘渠道的效果分析
    包括申请量、面试量、入职量、人均招聘成本、ROI等指标
    """
    try:
        conn = get_db_connection()
        
        where_conditions = []
        params = []
        
        if start_date:
            where_conditions.append("apply_date >= %s")
            params.append(start_date)
        if end_date:
            where_conditions.append("apply_date <= %s")
            params.append(end_date)
        
        where_clause = "WHERE " + " AND ".join(where_conditions) if where_conditions else ""
        
        query = f"""
            SELECT 
                channel,
                COUNT(*) as applicants,
                SUM(CASE WHEN interview_status = 'completed' THEN 1 ELSE 0 END) as interviews,
                SUM(CASE WHEN onboard_status = 'completed' THEN 1 ELSE 0 END) as hires,
                AVG(channel_cost) as avg_channel_cost,
                SUM(CASE WHEN onboard_status = 'completed' THEN channel_cost ELSE 0 END) as total_hire_cost
            FROM recruitment_applications
            {where_clause}
            GROUP BY channel
            HAVING COUNT(*) > 0
            ORDER BY hires DESC
        """
        
        df = pd.read_sql(query, conn, params=params)
        conn.close()
        
        if len(df) == 0:
            return []
        
        # 计算人均招聘成本和ROI
        result = []
        for _, row in df.iterrows():
            hires = int(row['hires'])
            total_cost = float(row['total_hire_cost']) if row['total_hire_cost'] else 0
            cost_per_hire = total_cost / hires if hires > 0 else 0
            
            # 简单ROI计算：假设每个新员工带来的平均收益为5000元
            roi = (hires * 5000 - total_cost) / total_cost * 100 if total_cost > 0 else 0
            
            result.append({
                "channel": row['channel'],
                "applicants": int(row['applicants']),
                "interviews": int(row['interviews']),
                "hires": hires,
                "cost_per_hire": round(cost_per_hire, 2),
                "roi": round(roi, 2)
            })
        
        return result
        
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"获取渠道效果数据失败: {str(e)}")

@router.get("/retention", response_model=List[RetentionAnalysisResponse])
async def get_retention_analysis(
    months: int = Query(6, description="查询最近几个月的数据", ge=1, le=24)
):
    """
    获取新员工留存分析
    展示30天和90天留存率
    """
    try:
        conn = get_db_connection()
        
        query = f"""
            SELECT 
                DATE_TRUNC('month', onboard_date)::date as month,
                COUNT(*) as hire_count,
                SUM(CASE WHEN (CURRENT_DATE - onboard_date) >= 30 AND is_active = true THEN 1 ELSE 0 END) as retained_30d,
                SUM(CASE WHEN (CURRENT_DATE - onboard_date) >= 90 AND is_active = true THEN 1 ELSE 0 END) as retained_90d
            FROM recruitment_applications
            WHERE onboard_status = 'completed'
              AND onboard_date >= CURRENT_DATE - INTERVAL '%s months'
            GROUP BY DATE_TRUNC('month', onboard_date)
            ORDER BY month DESC
        """
        
        df = pd.read_sql(query, conn, params=(months,))
        conn.close()
        
        if len(df) == 0:
            return []
        
        result = []
        for _, row in df.iterrows():
            hire_count = int(row['hire_count'])
            retained_30d = int(row['retained_30d'])
            retained_90d = int(row['retained_90d'])
            
            result.append({
                "month": row['month'].strftime("%Y-%m"),
                "hire_count": hire_count,
                "retained_30d": retained_30d,
                "retained_90d": retained_90d,
                "retention_rate_30d": round(retained_30d / hire_count * 100, 2) if hire_count > 0 else 0,
                "retention_rate_90d": round(retained_90d / hire_count * 100, 2) if hire_count > 0 else 0
            })
        
        return result
        
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"获取留存分析数据失败: {str(e)}")

@router.get("/overview")
async def get_recruitment_overview(
    start_date: Optional[date] = Query(None, description="开始日期"),
    end_date: Optional[date] = Query(None, description="结束日期")
):
    """
    获取招聘概览数据
    """
    try:
        conn = get_db_connection()
        
        where_conditions = []
        params = []
        
        if start_date:
            where_conditions.append("apply_date >= %s")
            params.append(start_date)
        if end_date:
            where_conditions.append("apply_date <= %s")
            params.append(end_date)
        
        where_clause = "WHERE " + " AND ".join(where_conditions) if where_conditions else ""
        
        query = f"""
            SELECT 
                COUNT(*) as total_applicants,
                SUM(CASE WHEN interview_status = 'completed' THEN 1 ELSE 0 END) as completed_interviews,
                SUM(CASE WHEN offer_status = 'accepted' THEN 1 ELSE 0 END) as accepted_offers,
                SUM(CASE WHEN onboard_status = 'completed' THEN 1 ELSE 0 END) as onboarded,
                AVG(CASE WHEN onboard_status = 'completed' THEN days_to_hire ELSE NULL END) as avg_days_to_hire,
                SUM(channel_cost) as total_cost
            FROM recruitment_applications
            {where_clause}
        """
        
        df = pd.read_sql(query, conn, params=params)
        conn.close()
        
        if len(df) == 0:
            return {
                "total_applicants": 0,
                "completed_interviews": 0,
                "accepted_offers": 0,
                "onboarded": 0,
                "avg_days_to_hire": 0,
                "total_cost": 0,
                "conversion_rate": 0
            }
        
        total = df['total_applicants'].iloc[0]
        onboarded = df['onboarded'].iloc[0]
        
        return {
            "total_applicants": int(total),
            "completed_interviews": int(df['completed_interviews'].iloc[0]),
            "accepted_offers": int(df['accepted_offers'].iloc[0]),
            "onboarded": int(onboarded),
            "avg_days_to_hire": round(float(df['avg_days_to_hire'].iloc[0]) if df['avg_days_to_hire'].iloc[0] else 0, 1),
            "total_cost": round(float(df['total_cost'].iloc[0]) if df['total_cost'].iloc[0] else 0, 2),
            "conversion_rate": round(onboarded / total * 100, 2) if total > 0 else 0
        }
        
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"获取招聘概览数据失败: {str(e)}")
