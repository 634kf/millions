//+------------------------------------------------------------------+
//|                                                   2025-02-02.mq5 |
//|                                                                  |
//|                                                                  |
//+------------------------------------------------------------------+
#property copyright ""
#property link      ""
#property version   "1.00"
//+------------------------------------------------------------------+
//| Script program start function                                    |
//+------------------------------------------------------------------+
void OnStart(){
    ObjectsDeleteAll(0, 0, -1);
    ChartStyle();
    // Hline("name", price, width, linecolor);
    // TrendLine("name", price1, price2, time1, time2, linecolor);
    // text("name", "text", step, Xdistance, Xsize, Ysize);
    HLine("High", 5445.05, 5, clrDeepPink);
    HLine("middle", 4365.38, 5, clrDarkRed);
    HLine("low", 4060.39, 5, clrDeepPink);
    HLine("caution1", 4829.28, 5, clrOrangeRed);
    HLine("caution2", 2294.78, 3, clrFireBrick);
    TrendLine("support1", 5445.05, 4739.99, D'2026.01.29 01:00:00', D'2026.05.12 01:00:00', clrDarkViolet);
    TrendLine("support2", 4701.65, 4381.39, D'2026.02.03 01:00:00', D'2026.03.24 01:00:00', clrDarkBlue);
    // text("text_1", "trump panic", 1);
}
double bid(){double res = SymbolInfoDouble(Symbol(),SYMBOL_BID); return(res);}
void ChartStyle(){
    double hundredPipDigits = 0.0;
    if(Symbol() == "GBPJPY" || Symbol() == "USDJPY"){hundredPipDigits = 1.0;}else
    if(Symbol() == "CL" || Symbol() == "USOIL"){hundredPipDigits = 1.0;}else
    if(Symbol() == "XAUUSD"){hundredPipDigits = 10.0;}else{
        int notice = MessageBox(
            StringFormat("This currency pair '%s'is not supported.", Symbol()) + "\n" +
            "Please register the broker or currency pair to the source code to continue." + "\n" +
            StringFormat("Edit ======> %s, %d", __FILE__, __LINE__),
            "NOTICE",
            MB_ICONINFORMATION | MB_OK | MB_DEFBUTTON1
        );
    }
    ChartSetInteger(ChartID(), CHART_MODE, CHART_CANDLES);
    ChartSetInteger(ChartID(), CHART_SHOW_PERIOD_SEP, true);
    ChartSetInteger(ChartID(), CHART_SHOW_GRID, false);
    ChartSetInteger(ChartID(), CHART_COLOR_FOREGROUND, clrGold);
    ChartSetInteger(ChartID(), CHART_COLOR_CHART_UP, clrOlive);
    ChartSetInteger(ChartID(), CHART_COLOR_CHART_DOWN, clrOlive);
    ChartSetInteger(ChartID(), CHART_SHOW_TRADE_LEVELS, false);
    double roundLinePrice = MathFloor(NormalizeDouble((bid()/hundredPipDigits), Digits()));
    for(int iCount = 0; iCount <= 50; iCount ++){
        if(iCount%2==0){
        ObjectCreate(0, "Round"+(string)iCount, OBJ_HLINE, 0, 0, (roundLinePrice+iCount)*hundredPipDigits);
        ObjectSetInteger(0, "Round"+(string)iCount, OBJPROP_COLOR, clrSnow);
        ObjectSetInteger(0, "Round"+(string)iCount, OBJPROP_STYLE, STYLE_DOT);
        ObjectSetInteger(0, "Round"+(string)iCount, OBJPROP_BACK, true);
        ObjectSetInteger(0, "Round"+(string)iCount, OBJPROP_SELECTABLE, false);
        ObjectSetInteger(0, "Round"+(string)iCount, OBJPROP_TIMEFRAMES, OBJ_PERIOD_H1);
        //ObjectSetInteger(0, "Round"+(string)iCount, OBJPROP_TIMEFRAMES, OBJ_PERIOD_H4);
        }
    }
    for(int iCount = 0; iCount >= -50; iCount --){
        if(iCount%2==0){
        ObjectCreate(0, "Round"+(string)iCount, OBJ_HLINE, 0, 0, (roundLinePrice+iCount)*hundredPipDigits);
        ObjectSetInteger(0, "Round"+(string)iCount, OBJPROP_COLOR, clrSnow);
        ObjectSetInteger(0, "Round"+(string)iCount, OBJPROP_STYLE, STYLE_DOT);
        ObjectSetInteger(0, "Round"+(string)iCount, OBJPROP_BACK, true);
        ObjectSetInteger(0, "Round"+(string)iCount, OBJPROP_SELECTABLE, false);
        ObjectSetInteger(0, "Round"+(string)iCount, OBJPROP_TIMEFRAMES, OBJ_PERIOD_H1);
        //ObjectSetInteger(0, "Round"+(string)iCount, OBJPROP_TIMEFRAMES, OBJ_PERIOD_H4);
        }
    }
    ChartRedraw(0);
}
void TrendLine(string name, double price_1, double price_2, datetime time_1, datetime time_2, int lineColor, bool visible=true, bool dot=false, int width=3){
    ObjectDelete(0, name);
    ObjectCreate(0, name, OBJ_TREND, 0, time_1, price_1, time_2, price_2);
    ObjectSetInteger(0, name, OBJPROP_COLOR, lineColor);
    ObjectSetInteger(0, name, OBJPROP_BACK, true);
    ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
    ObjectSetInteger(0, name, OBJPROP_RAY, true);
    ObjectSetInteger(0, name, OBJPROP_RAY_LEFT, false);
    ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, true);
    ObjectSetInteger(0, name, OBJPROP_SELECTABLE, true);
    ObjectSetInteger(0, name, OBJPROP_SELECTED, false);
    ObjectSetInteger(0, name, OBJPROP_TIMEFRAMES, OBJ_ALL_PERIODS);
    if(dot){ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DOT);}
    if(visible){ObjectSetInteger(0, name, OBJPROP_TIMEFRAMES, OBJ_PERIOD_H1);}else
    if(!visible){ObjectSetInteger(0, name, OBJPROP_TIMEFRAMES, OBJ_NO_PERIODS);}
    ChartRedraw(0);
}
void HLine(string name, double price, int width, int linecolor){
    ObjectCreate(0, name, OBJ_HLINE, 0, 0, price);
    ObjectSetInteger(0, name, OBJPROP_COLOR, linecolor);
    ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_SOLID);
    ObjectSetInteger(0, name, OBJPROP_BACK, true);
    ObjectSetInteger(0, name, OBJPROP_SELECTABLE, true);
    ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
    ChartRedraw(0);
}
void text(string name, string text, int step, int Xdistance=150, int Xsize=800, int Ysize=35){
    int Ydistance = 0;
    switch(step){
        case 8: Ydistance = 500; break;
        case 7: Ydistance = 430; break;
        case 6: Ydistance = 360; break;
        case 5: Ydistance = 290; break;
        case 4: Ydistance = 220; break;
        case 3: Ydistance = 150; break;
        case 2: Ydistance = 80; break;
        case 1: Ydistance = 10; break;
        default: Ydistance = 5; break;
    }
    ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
    ObjectSetInteger(0, name, OBJPROP_COLOR, clrWhite);
    ObjectSetInteger(0, name, OBJPROP_BACK, true);
    ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
    ObjectSetInteger(0, name, OBJPROP_SELECTED, false);
    ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
    ObjectSetInteger(0, name, OBJPROP_ZORDER, 0);
    ObjectSetString(0, name, OBJPROP_TEXT, text);
    ObjectSetString(0, name, OBJPROP_FONT, "Arial");
    ObjectSetInteger(0, name, OBJPROP_FONTSIZE,12);
    ObjectSetInteger(0, name, OBJPROP_CORNER,CORNER_LEFT_UPPER);
    ObjectSetInteger(0, name, OBJPROP_XDISTANCE,Xdistance);
    ObjectSetInteger(0, name, OBJPROP_YDISTANCE, Ydistance);
    ObjectSetInteger(0, name, OBJPROP_XSIZE,Xsize);
    ObjectSetInteger(0, name, OBJPROP_YSIZE,Ysize);
    ObjectSetInteger(0, name, OBJPROP_BGCOLOR,clrBlack);
    ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR,clrBlack);
    ObjectSetInteger(0, name, OBJPROP_STATE, false);
    ChartRedraw(0);
}