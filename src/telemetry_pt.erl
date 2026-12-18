-module(telemetry_pt).

-include("telemetry.hrl").

-export([from_handlers/1,
         persist/1,
         list_for_event/2,
         list_by_prefix/2,
         insert/5,
         delete/2]).

%% A node holds the handlers of the event named by the path to it.
-type trie() :: {[#handler{}], #{atom() => trie()}}.

-spec from_handlers([#handler{}]) -> trie().
from_handlers(Handlers) ->
    lists:foldl(fun add/2, {[], #{}}, Handlers).

persist(_Trie) -> error.

list_for_event({_Handlers, Children}, [Segment | Rest]) ->
    case Children of
        #{Segment := Node} -> list_for_event(Node, Rest);
        _ -> []
    end;
list_for_event({Handlers, _Children}, []) ->
    Handlers;
list_for_event(_Node, _EventName) ->
    [].

list_by_prefix({_Handlers, Children}, [Segment | Rest]) ->
    case Children of
        #{Segment := Node} -> list_by_prefix(Node, Rest);
        _ -> []
    end;
list_by_prefix({Handlers, Children}, []) ->
    maps:fold(fun(_Segment, Node, Acc) -> list_by_prefix(Node, []) ++ Acc end,
              Handlers,
              Children).

insert(Trie, _HandlerId, [], _Function, _Config) ->
    {ok, Trie};
insert(Trie, HandlerId, [EventName | Rest], Function, Config) ->
    case lists:keymember(HandlerId, #handler.id, list_for_event(Trie, EventName)) of
        true ->
            {error, already_exists};
        false ->
            Handler = #handler{id=HandlerId,
                               event_name=EventName,
                               function=Function,
                               config=Config},
            insert(add(Handler, Trie), HandlerId, Rest, Function, Config)
    end.

add(#handler{event_name=EventName} = Handler, Trie) ->
    add(EventName, Handler, Trie).

add([Segment | Rest], Handler, {Handlers, Children}) ->
    Node = maps:get(Segment, Children, {[], #{}}),
    {Handlers, Children#{Segment => add(Rest, Handler, Node)}};
add([], Handler, {Handlers, Children}) ->
    {[Handler | Handlers], Children}.

delete(Trie, HandlerId) ->
    case delete_handler(Trie, HandlerId) of
        Trie -> {error, not_found};
        NewTrie -> {ok, NewTrie}
    end.

delete_handler({Handlers, Children}, HandlerId) ->
    {lists:keydelete(HandlerId, #handler.id, Handlers),
     maps:filtermap(fun(_Segment, Node) ->
                            case delete_handler(Node, HandlerId) of
                                {[], Empty} when map_size(Empty) =:= 0 -> false;
                                NewNode -> {true, NewNode}
                            end
                    end,
                    Children)}.
