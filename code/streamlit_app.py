"""
MIS 381N Group Project: Medicine Data Warehouse Dashboard
Team HNP - Streamlit dashboard with 3 Gold-layer visualizations.

This runs as a Streamlit-in-Snowflake app: it uses the active Snowflake session
(no credentials needed) and reads directly from the GOLD dynamic tables.
Deploy it in Snowsight (Projects -> Streamlit) using the DB_TEAM_HNP database.
"""

import streamlit as st
import pandas as pd
import plotly.express as px
import plotly.graph_objects as go
from snowflake.snowpark.context import get_active_session

# =====================================================================
# PAGE CONFIGURATION
# =====================================================================

st.set_page_config(
    page_title="Medicine Analytics Dashboard",
    page_icon="💊",
    layout="wide",
)

# =====================================================================
# SNOWFLAKE CONNECTION (automatic in Streamlit-in-Snowflake)
# =====================================================================

session = get_active_session()

# =====================================================================
# DATA LOADING FUNCTIONS
# =====================================================================


@st.cache_data
def load_manufacturer_performance():
    """Load manufacturer performance data from the Gold layer."""
    query = """
    SELECT
        MANUFACTURER,
        TOTAL_MEDICINES,
        AVG_EXCELLENT_REVIEW_PCT,
        AVG_AVERAGE_REVIEW_PCT,
        AVG_POOR_REVIEW_PCT,
        OVERALL_QUALITY_SCORE,
        HIGH_PERFORMING_MEDICINE_COUNT
    FROM DB_TEAM_HNP.GOLD.DM_MANUFACTURER_PERFORMANCE
    WHERE TOTAL_MEDICINES >= 5
    ORDER BY OVERALL_QUALITY_SCORE DESC
    LIMIT 20
    """
    return session.sql(query).to_pandas()


@st.cache_data
def load_top_medicines():
    """Load top-performing medicines from the Gold layer."""
    query = """
    SELECT
        MEDICINE_NAME,
        MANUFACTURER,
        EXCELLENT_REVIEW_PERCENTAGE,
        OVERALL_QUALITY_SCORE,
        PERFORMANCE_CATEGORY,
        INGREDIENT_COUNT,
        SIDE_EFFECT_COUNT,
        OVERALL_RANK
    FROM DB_TEAM_HNP.GOLD.DM_TOP_MEDICINES
    WHERE OVERALL_RANK <= 50
    ORDER BY OVERALL_RANK
    """
    return session.sql(query).to_pandas()


@st.cache_data
def load_ingredient_analysis():
    """Load ingredient analysis from the Gold layer."""
    query = """
    SELECT
        INGREDIENT_NAME,
        DOSAGE,
        MEDICINE_COUNT,
        AVG_EXCELLENT_REVIEW_PCT,
        INGREDIENT_QUALITY_SCORE,
        BEST_MEDICINE,
        POPULARITY_RANK
    FROM DB_TEAM_HNP.GOLD.DM_INGREDIENT_ANALYSIS
    WHERE POPULARITY_RANK <= 30
    ORDER BY POPULARITY_RANK
    """
    return session.sql(query).to_pandas()


# =====================================================================
# MAIN APPLICATION
# =====================================================================

st.title("💊 Medicine Data Warehouse Analytics Dashboard")
st.markdown("### MIS 381N Group Project - Team HNP")
st.markdown("---")

with st.spinner("Loading data from Gold layer..."):
    manufacturer_df = load_manufacturer_performance()
    top_medicines_df = load_top_medicines()
    ingredient_df = load_ingredient_analysis()

# Sidebar info
st.sidebar.markdown("## 📊 Dashboard Metrics")
st.sidebar.metric("Manufacturers Analyzed", len(manufacturer_df))
st.sidebar.metric("Top Medicines", len(top_medicines_df))
st.sidebar.metric("Ingredients Tracked", len(ingredient_df))

st.sidebar.markdown("---")
st.sidebar.markdown("## 📋 Gold Layer Tables")
st.sidebar.markdown("✅ DM_MANUFACTURER_PERFORMANCE")
st.sidebar.markdown("✅ DM_TOP_MEDICINES")
st.sidebar.markdown("✅ DM_INGREDIENT_ANALYSIS")

# =====================================================================
# VISUALIZATION 1: Manufacturer Performance Analysis
# =====================================================================

st.header("📊 Visualization 1: Manufacturer Performance Analysis")
st.markdown("**Business Question**: Which manufacturers produce the highest-quality medicines?")
st.markdown("**Data Source**: `GOLD.DM_MANUFACTURER_PERFORMANCE`")

tab1, tab2 = st.tabs(["📈 Quality Score Ranking", "📊 Review Distribution"])

with tab1:
    fig1 = go.Figure()
    fig1.add_trace(go.Bar(
        x=manufacturer_df['MANUFACTURER'],
        y=manufacturer_df['OVERALL_QUALITY_SCORE'],
        text=manufacturer_df['OVERALL_QUALITY_SCORE'].round(3),
        textposition='outside',
        marker_color=manufacturer_df['OVERALL_QUALITY_SCORE'],
        marker_colorscale='Greens',
        hovertemplate='<b>%{x}</b><br>Quality Score: %{y:.4f}<br><extra></extra>',
    ))
    fig1.update_layout(
        title='Top 20 Manufacturers by Overall Quality Score',
        xaxis_title='Manufacturer',
        yaxis_title='Quality Score (0-1 scale)',
        height=500,
        xaxis_tickangle=-45,
        showlegend=False,
    )
    st.plotly_chart(fig1, use_container_width=True)

    col1, col2, col3 = st.columns(3)
    with col1:
        best_manufacturer = manufacturer_df.iloc[0]
        st.metric(
            "🏆 Best Manufacturer",
            best_manufacturer['MANUFACTURER'],
            f"Score: {best_manufacturer['OVERALL_QUALITY_SCORE']:.3f}",
        )
    with col2:
        avg_score = manufacturer_df['OVERALL_QUALITY_SCORE'].mean()
        st.metric("📊 Average Quality Score", f"{avg_score:.3f}", "Across top 20")
    with col3:
        total_medicines = manufacturer_df['TOTAL_MEDICINES'].sum()
        st.metric("💊 Total Medicines", f"{total_medicines:,}", "From top 20 manufacturers")

with tab2:
    fig2 = go.Figure()
    fig2.add_trace(go.Bar(
        name='Excellent Reviews',
        x=manufacturer_df['MANUFACTURER'],
        y=manufacturer_df['AVG_EXCELLENT_REVIEW_PCT'],
        marker_color='green',
    ))
    fig2.add_trace(go.Bar(
        name='Average Reviews',
        x=manufacturer_df['MANUFACTURER'],
        y=manufacturer_df['AVG_AVERAGE_REVIEW_PCT'],
        marker_color='orange',
    ))
    fig2.add_trace(go.Bar(
        name='Poor Reviews',
        x=manufacturer_df['MANUFACTURER'],
        y=manufacturer_df['AVG_POOR_REVIEW_PCT'],
        marker_color='red',
    ))
    fig2.update_layout(
        barmode='stack',
        title='Review Distribution by Manufacturer',
        xaxis_title='Manufacturer',
        yaxis_title='Average Review Percentage',
        height=500,
        xaxis_tickangle=-45,
    )
    st.plotly_chart(fig2, use_container_width=True)

st.markdown("---")

# =====================================================================
# VISUALIZATION 2: Top-Performing Medicines
# =====================================================================

st.header("🏆 Visualization 2: Top-Performing Medicines")
st.markdown("**Business Question**: Which medicines deliver the best customer satisfaction?")
st.markdown("**Data Source**: `GOLD.DM_TOP_MEDICINES`")

col1, col2 = st.columns([1, 3])
with col1:
    categories = ['All'] + list(top_medicines_df['PERFORMANCE_CATEGORY'].unique())
    selected_category = st.selectbox("Filter by Performance", categories)

if selected_category != 'All':
    filtered_medicines = top_medicines_df[
        top_medicines_df['PERFORMANCE_CATEGORY'] == selected_category
    ]
else:
    filtered_medicines = top_medicines_df

tab1, tab2 = st.tabs(["📋 Leaderboard Table", "📈 Performance vs Complexity"])

with tab1:
    display_df = filtered_medicines[[
        'OVERALL_RANK', 'MEDICINE_NAME', 'MANUFACTURER',
        'EXCELLENT_REVIEW_PERCENTAGE', 'OVERALL_QUALITY_SCORE',
        'PERFORMANCE_CATEGORY',
    ]].head(20)

    formatted_df = display_df.copy()
    formatted_df['EXCELLENT_REVIEW_PERCENTAGE'] = formatted_df['EXCELLENT_REVIEW_PERCENTAGE'].apply(lambda x: f"{x:.1f}%")
    formatted_df['OVERALL_QUALITY_SCORE'] = formatted_df['OVERALL_QUALITY_SCORE'].apply(lambda x: f"{x:.4f}")

    st.dataframe(formatted_df, use_container_width=True, height=600)

    csv = filtered_medicines.to_csv(index=False)
    st.download_button(
        label="📥 Download Full Data as CSV",
        data=csv,
        file_name="top_medicines.csv",
        mime="text/csv",
    )

with tab2:
    fig3 = px.scatter(
        filtered_medicines.head(30),
        x='INGREDIENT_COUNT',
        y='EXCELLENT_REVIEW_PERCENTAGE',
        size='OVERALL_QUALITY_SCORE',
        color='PERFORMANCE_CATEGORY',
        hover_data=['MEDICINE_NAME', 'MANUFACTURER'],
        title='Medicine Performance vs Ingredient Complexity (Top 30)',
        labels={
            'INGREDIENT_COUNT': 'Number of Ingredients',
            'EXCELLENT_REVIEW_PERCENTAGE': 'Excellent Review %',
        },
        color_discrete_map={
            'Excellent Performer': 'green',
            'Good Performer': 'lightgreen',
            'Average Performer': 'orange',
            'Below Average': 'red',
        },
    )
    fig3.update_layout(height=500)
    st.plotly_chart(fig3, use_container_width=True)
    st.markdown("**💡 Insight**: This chart shows whether medicine complexity (number of ingredients) correlates with performance.")

st.markdown("---")

# =====================================================================
# VISUALIZATION 3: Ingredient Analysis
# =====================================================================

st.header("🧪 Visualization 3: Ingredient Popularity & Performance")
st.markdown("**Business Question**: Which ingredients are most common and how do they perform?")
st.markdown("**Data Source**: `GOLD.DM_INGREDIENT_ANALYSIS`")

tab1, tab2 = st.tabs(["📊 Popularity Ranking", "⭐ Quality Analysis"])

with tab1:
    top_15_ingredients = ingredient_df.head(15)
    fig4 = go.Figure()
    fig4.add_trace(go.Bar(
        x=top_15_ingredients['MEDICINE_COUNT'],
        y=top_15_ingredients['INGREDIENT_NAME'],
        orientation='h',
        text=top_15_ingredients['MEDICINE_COUNT'],
        textposition='outside',
        marker_color=top_15_ingredients['MEDICINE_COUNT'],
        marker_colorscale='Blues',
        hovertemplate='<b>%{y}</b><br>Used in %{x} medicines<br><extra></extra>',
    ))
    fig4.update_layout(
        title='Top 15 Most Popular Ingredients',
        xaxis_title='Number of Medicines',
        yaxis_title='Ingredient',
        height=600,
        yaxis={'categoryorder': 'total ascending'},
    )
    st.plotly_chart(fig4, use_container_width=True)

    col1, col2, col3 = st.columns(3)
    with col1:
        most_popular = ingredient_df.iloc[0]
        st.metric(
            "🥇 Most Popular Ingredient",
            most_popular['INGREDIENT_NAME'],
            f"{most_popular['MEDICINE_COUNT']} medicines",
        )
    with col2:
        avg_medicines = ingredient_df['MEDICINE_COUNT'].mean()
        st.metric("📊 Average Usage", f"{avg_medicines:.0f} medicines", "Per ingredient")
    with col3:
        total_unique = len(ingredient_df)
        st.metric("🧪 Unique Ingredients", total_unique, "In top 30")

with tab2:
    fig5 = px.scatter(
        ingredient_df,
        x='MEDICINE_COUNT',
        y='AVG_EXCELLENT_REVIEW_PCT',
        size='INGREDIENT_QUALITY_SCORE',
        color='INGREDIENT_QUALITY_SCORE',
        hover_data=['INGREDIENT_NAME', 'DOSAGE', 'BEST_MEDICINE'],
        title='Ingredient Popularity vs Quality Performance',
        labels={
            'MEDICINE_COUNT': 'Number of Medicines Using This Ingredient',
            'AVG_EXCELLENT_REVIEW_PCT': 'Average Excellent Review %',
            'INGREDIENT_QUALITY_SCORE': 'Quality Score',
        },
        color_continuous_scale='RdYlGn',
    )
    fig5.update_layout(height=500)
    st.plotly_chart(fig5, use_container_width=True)
    st.markdown("**💡 Insight**: This shows whether popular ingredients also perform well, or whether niche ingredients have higher quality.")

    with st.expander("📋 View Detailed Ingredient Data"):
        st.dataframe(
            ingredient_df[[
                'POPULARITY_RANK', 'INGREDIENT_NAME', 'DOSAGE',
                'MEDICINE_COUNT', 'AVG_EXCELLENT_REVIEW_PCT',
                'INGREDIENT_QUALITY_SCORE', 'BEST_MEDICINE',
            ]].style.format({
                'AVG_EXCELLENT_REVIEW_PCT': '{:.2f}%',
                'INGREDIENT_QUALITY_SCORE': '{:.4f}',
            }),
            use_container_width=True,
        )

st.markdown("---")

# =====================================================================
# FOOTER
# =====================================================================

st.markdown("### 📊 Dashboard Summary")
st.markdown("""
This dashboard provides three key business insights:

1. **Manufacturer Performance**: Identifies which pharmaceutical companies produce the highest-quality medicines
2. **Top Medicines**: Ranks medicines by customer satisfaction to guide promotion and stocking decisions
3. **Ingredient Analysis**: Shows which active ingredients are most popular and how they perform

**Data Source**: Snowflake Gold Layer (DB_TEAM_HNP.GOLD schema)
**Update Frequency**: Dynamic tables refresh every 1 hour
""")

st.markdown("---")
st.markdown("*MIS 381N Information Management - University of Texas at Austin - McCombs School of Business*")
