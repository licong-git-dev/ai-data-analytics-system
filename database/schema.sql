-- AI数据分析系统数据库架构
-- 针对蓝领招聘和骑手租车场景

-- 创建扩展
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pg_stat_statements";

-- ==============================
-- 1. 系统基础表
-- ==============================

-- 用户表
CREATE TABLE users (
    user_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    username VARCHAR(50) UNIQUE NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    hashed_password VARCHAR(255) NOT NULL,
    full_name VARCHAR(100),
    role VARCHAR(20) NOT NULL DEFAULT 'user', -- admin, analyst, manager, viewer
    is_active BOOLEAN DEFAULT true,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 角色权限表
CREATE TABLE roles (
    role_id SERIAL PRIMARY KEY,
    role_name VARCHAR(50) UNIQUE NOT NULL,
    permissions JSONB NOT NULL DEFAULT '{}'::JSONB,
    description TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 操作日志表
CREATE TABLE operation_logs (
    log_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES users(user_id),
    operation_type VARCHAR(50) NOT NULL,
    table_name VARCHAR(50),
    record_id VARCHAR(100),
    old_value JSONB,
    new_value JSONB,
    ip_address VARCHAR(50),
    user_agent TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ==============================
-- 2. 招聘业务表
-- ==============================

-- 招聘申请表
CREATE TABLE recruitment_applications (
    application_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    candidate_name VARCHAR(100) NOT NULL,
    phone VARCHAR(20) UNIQUE NOT NULL,
    id_card VARCHAR(20) UNIQUE,
    gender VARCHAR(10),
    age INTEGER,
    region VARCHAR(100),
    apply_position VARCHAR(100) NOT NULL, -- 骑手、分拣员、保安等
    channel VARCHAR(50) NOT NULL, -- 招聘渠道：58同城、BOSS直聘、线下门店、转介绍等
    channel_cost DECIMAL(10,2) DEFAULT 0, -- 该渠道获客成本
    apply_date DATE NOT NULL DEFAULT CURRENT_DATE,
    
    -- 面试流程
    interview_date DATE,
    interview_status VARCHAR(20) DEFAULT 'pending', -- pending, scheduled, completed, failed
    interview_score INTEGER,
    interview_notes TEXT,
    
    -- Offer流程
    offer_date DATE,
    offer_status VARCHAR(20) DEFAULT 'pending', -- pending, sent, accepted, rejected
    offer_salary DECIMAL(10,2),
    
    -- 入职流程
    onboard_date DATE,
    onboard_status VARCHAR(20) DEFAULT 'pending', -- pending, completed, cancelled
    days_to_hire INTEGER, -- 从申请到入职的天数
    
    -- 在职状态
    is_active BOOLEAN DEFAULT false,
    leave_date DATE,
    leave_reason TEXT,
    
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 招聘渠道表
CREATE TABLE recruitment_channels (
    channel_id SERIAL PRIMARY KEY,
    channel_name VARCHAR(50) UNIQUE NOT NULL,
    channel_type VARCHAR(20) NOT NULL, -- online, offline, referral
    cost_per_application DECIMAL(10,2) DEFAULT 0,
    is_active BOOLEAN DEFAULT true,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ==============================
-- 3. 骑手业务表
-- ==============================

-- 骑手信息表
CREATE TABLE riders (
    rider_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    application_id UUID REFERENCES recruitment_applications(application_id),
    name VARCHAR(100) NOT NULL,
    phone VARCHAR(20) UNIQUE NOT NULL,
    id_card VARCHAR(20) UNIQUE NOT NULL,
    gender VARCHAR(10),
    age INTEGER,
    region VARCHAR(100),
    hire_date DATE NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'active', -- active, inactive, suspended, resigned
    vehicle_type VARCHAR(20), -- 电动车、摩托车、汽车
    vehicle_number VARCHAR(50),
    health_certificate_expiry DATE,
    driver_license_expiry DATE,
    bank_card VARCHAR(50),
    emergency_contact VARCHAR(100),
    emergency_phone VARCHAR(20),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 骑手订单表
CREATE TABLE rider_orders (
    order_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    rider_id UUID REFERENCES riders(rider_id) NOT NULL,
    order_number VARCHAR(50) UNIQUE NOT NULL,
    platform VARCHAR(50) NOT NULL, -- 美团、饿了么、闪送等
    order_type VARCHAR(20) NOT NULL, -- 外卖、跑腿、生鲜
    order_time TIMESTAMP NOT NULL,
    accept_time TIMESTAMP,
    pickup_time TIMESTAMP,
    deliver_time TIMESTAMP,
    finish_time TIMESTAMP,
    order_amount DECIMAL(10,2) NOT NULL, -- 订单金额
    rider_income DECIMAL(10,2) NOT NULL, -- 骑手收入
    distance DECIMAL(5,2), -- 配送距离（公里）
    merchant_name VARCHAR(100),
    merchant_address TEXT,
    customer_address TEXT,
    status VARCHAR(20) NOT NULL DEFAULT 'pending', -- pending, accepted, picked, delivering, completed, cancelled, abnormal
    cancel_reason TEXT,
    exception_type VARCHAR(50), -- 超时、投诉、破损等
    exception_fine DECIMAL(10,2) DEFAULT 0,
    rating INTEGER, -- 用户评分
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 骑手考勤表
CREATE TABLE rider_attendance (
    attendance_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    rider_id UUID REFERENCES riders(rider_id) NOT NULL,
    attendance_date DATE NOT NULL,
    check_in_time TIMESTAMP,
    check_out_time TIMESTAMP,
    working_hours DECIMAL(4,2), -- 工作时长
    status VARCHAR(20) NOT NULL DEFAULT 'present', -- present, absent, late, early_leave, leave
    leave_type VARCHAR(20), -- sick_leave, personal_leave, annual_leave
    notes TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(rider_id, attendance_date)
);

-- 骑手薪资表
CREATE TABLE rider_salary (
    salary_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    rider_id UUID REFERENCES riders(rider_id) NOT NULL,
    salary_month VARCHAR(7) NOT NULL, -- 格式：2024-01
    base_salary DECIMAL(10,2) DEFAULT 0,
    order_commission DECIMAL(10,2) DEFAULT 0,
    bonus DECIMAL(10,2) DEFAULT 0,
    deductions DECIMAL(10,2) DEFAULT 0,
    fine DECIMAL(10,2) DEFAULT 0,
    car_rental_fee DECIMAL(10,2) DEFAULT 0, -- 租车费用
    insurance_fee DECIMAL(10,2) DEFAULT 0,
    tax DECIMAL(10,2) DEFAULT 0,
    net_salary DECIMAL(10,2) NOT NULL,
    payment_date DATE,
    payment_status VARCHAR(20) DEFAULT 'unpaid', -- unpaid, paid, failed
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(rider_id, salary_month)
);

-- ==============================
-- 4. 租车业务表
-- ==============================

-- 车辆信息表
CREATE TABLE vehicles (
    vehicle_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    vehicle_type VARCHAR(20) NOT NULL, -- 电动车、摩托车、汽车
    brand VARCHAR(50) NOT NULL,
    model VARCHAR(50),
    plate_number VARCHAR(20) UNIQUE,
    vin_number VARCHAR(50) UNIQUE,
    purchase_date DATE NOT NULL,
    purchase_price DECIMAL(10,2) NOT NULL,
    current_value DECIMAL(10,2),
    status VARCHAR(20) NOT NULL DEFAULT 'available', -- available, rented, maintenance, scrapped
    region VARCHAR(100),
    battery_capacity DECIMAL(5,2), -- 电池容量（Ah）
    max_range DECIMAL(5,2), -- 续航里程（公里）
    last_maintenance_date DATE,
    next_maintenance_date DATE,
    maintenance_count INTEGER DEFAULT 0,
    total_maintenance_cost DECIMAL(10,2) DEFAULT 0,
    notes TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 租车合同表
CREATE TABLE rental_contracts (
    contract_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    contract_number VARCHAR(50) UNIQUE NOT NULL,
    rider_id UUID REFERENCES riders(rider_id) NOT NULL,
    vehicle_id UUID REFERENCES vehicles(vehicle_id) NOT NULL,
    start_date DATE NOT NULL,
    end_date DATE,
    rental_type VARCHAR(20) NOT NULL, -- daily, weekly, monthly, long_term
    daily_rent DECIMAL(10,2) NOT NULL,
    monthly_rent DECIMAL(10,2),
    deposit DECIMAL(10,2) NOT NULL,
    deposit_paid BOOLEAN DEFAULT false,
    deposit_refunded BOOLEAN DEFAULT false,
    refund_date DATE,
    status VARCHAR(20) NOT NULL DEFAULT 'active', -- active, expired, terminated, cancelled
    terminate_reason TEXT,
    notes TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 车辆维修记录表
CREATE TABLE vehicle_maintenance (
    maintenance_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    vehicle_id UUID REFERENCES vehicles(vehicle_id) NOT NULL,
    maintenance_date DATE NOT NULL,
    maintenance_type VARCHAR(50) NOT NULL, -- regular, repair, accident
    description TEXT NOT NULL,
    cost DECIMAL(10,2) NOT NULL,
    mileage INTEGER, -- 维修时里程
    workshop VARCHAR(100),
    mechanic VARCHAR(100),
    parts_replaced JSONB, -- 更换的零部件
    next_maintenance_date DATE,
    notes TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 车辆事故记录表
CREATE TABLE vehicle_accidents (
    accident_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    vehicle_id UUID REFERENCES vehicles(vehicle_id) NOT NULL,
    rider_id UUID REFERENCES riders(rider_id),
    accident_date TIMESTAMP NOT NULL,
    location TEXT,
    description TEXT NOT NULL,
   责任方 VARCHAR(20), -- 我方、对方、双方、第三方
    damage程度 VARCHAR(20), -- 轻微、中等、严重
    repair_cost DECIMAL(10,2) DEFAULT 0,
    insurance_claim DECIMAL(10,2) DEFAULT 0,
    rider_compensation DECIMAL(10,2) DEFAULT 0,
    police_report_number VARCHAR(50),
    status VARCHAR(20) DEFAULT 'pending', -- pending, processing, completed
    notes TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ==============================
-- 5. 财务表
-- ==============================

-- 收支记录表
CREATE TABLE financial_transactions (
    transaction_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    transaction_type VARCHAR(20) NOT NULL, -- income, expense
    category VARCHAR(50) NOT NULL, -- 招聘成本、租车收入、维修支出、薪资支出等
    amount DECIMAL(12,2) NOT NULL,
    transaction_date DATE NOT NULL,
    related_id VARCHAR(100), -- 关联的业务ID
    related_type VARCHAR(50), -- 关联的业务类型
    description TEXT,
    payment_method VARCHAR(50),
    operator UUID REFERENCES users(user_id),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 月度财务报表
CREATE TABLE financial_monthly_report (
    report_id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    report_month VARCHAR(7) UNIQUE NOT NULL, -- 格式：2024-01
    
    -- 收入
    rental_income DECIMAL(12,2) DEFAULT 0, -- 租车收入
    service_fee_income DECIMAL(12,2) DEFAULT 0, -- 服务费收入
    other_income DECIMAL(12,2) DEFAULT 0, -- 其他收入
    total_income DECIMAL(12,2) DEFAULT 0,
    
    -- 支出
    recruitment_cost DECIMAL(12,2) DEFAULT 0, -- 招聘成本
    vehicle_maintenance_cost DECIMAL(12,2) DEFAULT 0, -- 车辆维修成本
    salary_cost DECIMAL(12,2) DEFAULT 0, -- 员工薪资
    rent_cost DECIMAL(12,2) DEFAULT 0, -- 场地租金
    utility_cost DECIMAL(12,2) DEFAULT 0, -- 水电费用
    insurance_cost DECIMAL(12,2) DEFAULT 0, -- 保险费用
    marketing_cost DECIMAL(12,2) DEFAULT 0, -- 营销费用
    other_expense DECIMAL(12,2) DEFAULT 0, -- 其他支出
    total_expense DECIMAL(12,2) DEFAULT 0,
    
    -- 利润
    gross_profit DECIMAL(12,2) DEFAULT 0,
    net_profit DECIMAL(12,2) DEFAULT 0,
    profit_margin DECIMAL(5,2) DEFAULT 0,
    
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ==============================
-- 6. 指标汇总表（用于快速查询）
-- ==============================

-- 每日指标表
CREATE TABLE metrics_daily (
    metric_date DATE PRIMARY KEY,
    
    -- 招聘指标
    new_applicants INTEGER DEFAULT 0,
    completed_interviews INTEGER DEFAULT 0,
    new_hires INTEGER DEFAULT 0,
    recruitment_cost DECIMAL(12,2) DEFAULT 0,
    
    -- 骑手指标
    active_riders INTEGER DEFAULT 0,
    total_orders INTEGER DEFAULT 0,
    completed_orders INTEGER DEFAULT 0,
    order_completion_rate DECIMAL(5,2) DEFAULT 0,
    total_rider_income DECIMAL(12,2) DEFAULT 0,
    
    -- 租车指标
    rented_vehicles INTEGER DEFAULT 0,
    vehicle_utilization_rate DECIMAL(5,2) DEFAULT 0,
    rental_income_daily DECIMAL(12,2) DEFAULT 0,
    maintenance_cost_daily DECIMAL(12,2) DEFAULT 0,
    
    -- 财务指标
    daily_income DECIMAL(12,2) DEFAULT 0,
    daily_expense DECIMAL(12,2) DEFAULT 0,
    daily_profit DECIMAL(12,2) DEFAULT 0,
    
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ==============================
-- 7. 索引优化
-- ==============================

-- 招聘表索引
CREATE INDEX idx_recruitment_apply_date ON recruitment_applications(apply_date);
CREATE INDEX idx_recruitment_channel ON recruitment_applications(channel);
CREATE INDEX idx_recruitment_region ON recruitment_applications(region);
CREATE INDEX idx_recruitment_onboard_status ON recruitment_applications(onboard_status);

-- 骑手表索引
CREATE INDEX idx_rider_status ON riders(status);
CREATE INDEX idx_rider_region ON riders(region);
CREATE INDEX idx_rider_hire_date ON riders(hire_date);

-- 订单表索引
CREATE INDEX idx_order_rider_id ON rider_orders(rider_id);
CREATE INDEX idx_order_order_time ON rider_orders(order_time);
CREATE INDEX idx_order_status ON rider_orders(status);
CREATE INDEX idx_order_platform ON rider_orders(platform);

-- 租车表索引
CREATE INDEX idx_vehicle_status ON vehicles(status);
CREATE INDEX idx_vehicle_region ON vehicles(region);
CREATE INDEX idx_contract_status ON rental_contracts(status);
CREATE INDEX idx_contract_rider_id ON rental_contracts(rider_id);
CREATE INDEX idx_contract_vehicle_id ON rental_contracts(vehicle_id);

-- 财务表索引
CREATE INDEX idx_transaction_date ON financial_transactions(transaction_date);
CREATE INDEX idx_transaction_type ON financial_transactions(transaction_type);
CREATE INDEX idx_transaction_category ON financial_transactions(category);

-- ==============================
-- 8. 初始化数据
-- ==============================

-- 初始化管理员用户
INSERT INTO users (username, email, hashed_password, full_name, role)
VALUES ('admin', 'admin@example.com', '$2b$12$LQv3c1yqBWVHxkd0LHAkCOYz6TtxMQJqhN8/LewdBPj8Hxqk2mK9y', '系统管理员', 'admin');

-- 初始化招聘渠道
INSERT INTO recruitment_channels (channel_name, channel_type, cost_per_application) VALUES
('BOSS直聘', 'online', 50.00),
('58同城', 'online', 30.00),
('赶集网', 'online', 25.00),
('线下门店', 'offline', 10.00),
('员工转介绍', 'referral', 100.00),
('抖音', 'online', 40.00),
('快手', 'online', 35.00),
('社区公告', 'offline', 5.00);

-- 初始化角色
INSERT INTO roles (role_name, permissions, description) VALUES
('admin', '{"all": true}', '系统管理员，拥有所有权限'),
('analyst', '{"view": true, "export": true, "query": true}', '数据分析师，可以查看和分析数据'),
('manager', '{"view": true, "export": true, "query": true, "manage": true}', '业务经理，可以管理数据和配置'),
('viewer', '{"view": true}', '查看者，仅可查看报表');
