package net.play5d.game.bvn.rollback
{
   import flash.display.DisplayObject;
   import flash.filters.BlurFilter;
   import flash.filters.ColorMatrixFilter;
   import flash.filters.DropShadowFilter;
   import flash.filters.GlowFilter;
   import flash.utils.getQualifiedClassName;

   public final class RollbackScriptFilters
   {
      private static const TYPES:Object={
         "flash.filters::BlurFilter":{type:BlurFilter,fields:["blurX","blurY","quality"]},
         "flash.filters::ColorMatrixFilter":{type:ColorMatrixFilter,fields:["matrix"]},
         "flash.filters::DropShadowFilter":{type:DropShadowFilter,fields:["distance","angle","color","alpha","blurX","blurY","strength","quality","inner","knockout","hideObject"]},
         "flash.filters::GlowFilter":{type:GlowFilter,fields:["color","alpha","blurX","blurY","strength","quality","inner","knockout"]}
      };

      public static function capture(filters:Array) : Array
      {
         var result:Array=[];
         for each(var filter:Object in filters){
            var kind:String=getQualifiedClassName(filter),schema:Object=TYPES[kind];
            if(!schema)return null; // Leave other native SWF styles under their authored timeline.
            var values:Array=[];
            for each(var field:String in schema.fields)values.push(filter[field]);
            result.push({kind:kind,values:values});
         }
         return result;
      }

      public static function restore(target:DisplayObject,state:Object) : void
      {
         if(state.hasOwnProperty("filters") && state.filters==null)return;
         var current:Array=target.filters,rows:Array=state.filters || [];
         if(!rows.length && (!current.length || capture(current)==null))return;
         if(RollbackState.canonical(rows)==RollbackState.canonical(capture(current)))return;
         var filters:Array=[];
         for each(var row:Object in rows){
            var schema:Object=TYPES[row.kind],type:Class=schema.type,filter:Object=new type();
            for(var i:int=0;i<schema.fields.length;i++)filter[schema.fields[i]]=row.values[i];
            filters.push(filter);
         }
         target.filters=filters;
      }
   }
}
