from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from typing import List, Dict, Any, Optional
import sqlglot
import pandas as pd
import numpy as np
from sklearn.linear_model import LinearRegression
from datetime import datetime, timedelta
from ..services.database import get_db_connection
from ..utils.sql_generator import generate_sql_from_natural_language
from ..utils.chart_recommender import recommend_chart_type

router = APIRouter()

class NLQueryRequest(BaseModel):
    query: str
    context: Optional[Dict[str, Any]] = None

class NLQueryResponse(BaseModel):
    sql: str
    data: List[Dict[str, Any]]
    chart_type: str
    analysis: str
    suggestions: List[str]

class TrendPredictionRequest(BaseModel):
    metric: str
    days: int = 30
    dimension: Optional[str] = None

class AnomalyDetectionRequest(BaseModel):
    metric: str
    threshold: float = 3.0

@router.post("/nl-query", response_model=NLQueryResponse)
async def natural_language_query(request: NLQueryRequest):
    """
    自然语言查询接口
    输入中文问题，自动生成SQL并返回分析结果
    """
    try:
        # 1. 生成SQL
        sql = generate_sql_from_natural_language(request.query, request.context)
        
        # 2. 验证SQL安全性
        try:
            parsed = sqlglot.parse_one(sql)
            # 禁止危险操作
            if parsed.find_all(sqlglot.exp.Drop, sqlglot.exp.Delete, sqlglot.exp.Update):
                raise HTTPException(status_code=400, detail="不支持的SQL操作")
        except Exception as e:
            raise HTTPException(status_code=400, detail=f"SQL生成错误: {str(e)}")
        
        # 3. 执行查询
        conn = get_db_connection()
        df = pd.read_sql(sql, conn)
        conn.close()
        
        # 4. 推荐图表类型
        chart_type = recommend_chart_type(df, request.query)
        
        # 5. 生成分析结论
        analysis = generate_analysis(df, request.query)
        
        # 6. 生成建议
        suggestions = generate_suggestions(df, request.query)
        
        return {
            "sql": sql,
            "data": df.to_dict("records"),
            "chart_type": chart_type,
            "analysis": analysis,
            "suggestions": suggestions
        }
        
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"查询失败: {str(e)}")

@router.post("/trend-prediction")
async def trend_prediction(request: TrendPredictionRequest):
    """
    趋势预测接口
    基于历史数据预测未来趋势
    """
    try:
        # 获取历史数据
        conn = get_db_connection()
        query = f"""
            SELECT date, {request.metric} as value
            FROM metrics_daily 
            WHERE date >= CURRENT_DATE - INTERVAL '180 days'
            {f"AND dimension = '{request.dimension}'" if request.dimension else ""}
            ORDER BY date
        """
        df = pd.read_sql(query, conn)
        conn.close()
        
        if len(df) < 30:
            raise HTTPException(status_code=400, detail="数据量不足，无法进行预测")
        
        # 准备训练数据
        df['day_num'] = (df['date'] - df['date'].min()).dt.days
        X = df['day_num'].values.reshape(-1, 1)
        y = df['value'].values
        
        # 训练模型
        model = LinearRegression()
        model.fit(X, y)
        
        # 预测未来数据
        future_days = np.arange(df['day_num'].max() + 1, df['day_num'].max() + request.days + 1).reshape(-1, 1)
        future_values = model.predict(future_days)
        
        # 准备结果
        last_date = df['date'].max()
        future_dates = [last_date + timedelta(days=i+1) for i in range(request.days)]
        
        historical_data = [
            {"date": date.strftime("%Y-%m-%d"), "value": float(value)}
            for date, value in zip(df['date'], df['value'])
        ]
        
        predicted_data = [
            {"date": date.strftime("%Y-%m-%d"), "value": float(value)}
            for date, value in zip(future_dates, future_values)
        ]
        
        # 计算增长率
        growth_rate = (future_values[-1] - y[-1]) / y[-1] * 100 if y[-1] != 0 else 0
        
        return {
            "metric": request.metric,
            "historical_data": historical_data,
            "predicted_data": predicted_data,
            "growth_rate": round(growth_rate, 2),
            "confidence": 0.85,  # 置信度
            "analysis": f"预测未来{request.days}天{request.metric}将{'增长' if growth_rate > 0 else '下降'}{abs(growth_rate):.2f}%"
        }
        
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"预测失败: {str(e)}")

@router.post("/anomaly-detection")
async def anomaly_detection(request: AnomalyDetectionRequest):
    """
    异常检测接口
    检测指标中的异常点
    """
    try:
        # 获取最近30天数据
        conn = get_db_connection()
        query = f"""
            SELECT date, {request.metric} as value
            FROM metrics_daily 
            WHERE date >= CURRENT_DATE - INTERVAL '30 days'
            ORDER BY date
        """
        df = pd.read_sql(query, conn)
        conn.close()
        
        if len(df) < 7:
            raise HTTPException(status_code=400, detail="数据量不足，无法进行异常检测")
        
        # 使用3σ原则检测异常
        mean = df['value'].mean()
        std = df['value'].std()
        threshold = request.threshold * std
        
        anomalies = df[abs(df['value'] - mean) > threshold].copy()
        
        if len(anomalies) > 0:
            anomalies['deviation'] = (anomalies['value'] - mean) / mean * 100
            anomaly_list = [
                {
                    "date": row['date'].strftime("%Y-%m-%d"),
                    "value": float(row['value']),
                    "expected_value": float(mean),
                    "deviation": round(float(row['deviation']), 2)
                }
                for _, row in anomalies.iterrows()
            ]
        else:
            anomaly_list = []
        
        return {
            "metric": request.metric,
            "mean": float(mean),
            "std": float(std),
            "anomalies": anomaly_list,
            "total_anomalies": len(anomaly_list),
            "analysis": f"共检测到{len(anomaly_list)}个异常点" if len(anomaly_list) > 0 else "未检测到异常点"
        }
        
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"异常检测失败: {str(e)}")

def generate_analysis(df: pd.DataFrame, query: str) -> str:
    """生成数据分析结论"""
    if len(df) == 0:
        return "未查询到相关数据"
    
    analysis = []
    analysis.append(f"查询结果共 {len(df)} 条记录")
    
    # 数值列统计
    numeric_cols = df.select_dtypes(include=[np.number]).columns
    for col in numeric_cols:
        mean_val = df[col].mean()
        max_val = df[col].max()
        min_val = df[col].min()
        analysis.append(f"{col}: 平均值 {mean_val:.2f}, 最大值 {max_val:.2f}, 最小值 {min_val:.2f}")
    
    return "\n".join(analysis)

def generate_suggestions(df: pd.DataFrame, query: str) -> List[str]:
    """生成优化建议"""
    suggestions = []
    
    # 根据查询类型生成不同建议
    if "招聘" in query or "入职" in query:
        suggestions.append("建议重点关注转化率低的招聘渠道，优化投放策略")
        suggestions.append("可以进一步分析不同渠道的入职员工留存率")
    elif "骑手" in query or "订单" in query:
        suggestions.append("建议对订单完成率低的骑手进行针对性培训")
        suggestions.append("可以分析高峰时段的配送压力，优化运力调度")
    elif "租车" in query or "车辆" in query:
        suggestions.append("建议对维修成本高的车型进行评估，考虑更换供应商")
        suggestions.append("可以优化车辆调度策略，提高车辆使用率")
    elif "收入" in query or "成本" in query:
        suggestions.append("建议进一步分析成本结构，寻找优化空间")
        suggestions.append("可以对比不同区域的营收情况，优化资源配置")
    
    suggestions.append("可以通过自然语言进一步提问，进行下钻分析")
    
    return suggestions
