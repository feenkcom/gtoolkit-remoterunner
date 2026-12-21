"
I am a method that creates a process or a promise without registering it in the GtRrProcessRegistry, as found by GtRrProcessRegistry class>>#unregisteredProcessCreatorsInMethodNodes:.
I hold the method node and its offending message nodes, see #selectors. #method answers the compiled method, or nil for a method node parsed from a source string.
"
Class {
	#name : #GtRrUnregisteredProcessCreator,
	#superclass : #Object,
	#instVars : [
		'methodNode',
		'nodes'
	],
	#category : #'RemoteRunner-Runner-State'
}

{ #category : #'instance creation' }
GtRrUnregisteredProcessCreator class >> methodNode: aMethodNode nodes: aCollectionOfMessageNodes [
	^self new setMethodNode: aMethodNode nodes: aCollectionOfMessageNodes
]

{ #category : #ui }
GtRrUnregisteredProcessCreator >> gtSourceFor: aView [
	<gtView>
	^(aView textEditor)
		title: 'Source';
		priority: 10;
		text: [methodNode source]
]

{ #category : #accessing }
GtRrUnregisteredProcessCreator >> method [
	"Answer the compiled method, or nil if the method node was parsed from a source string"
	^methodNode compiledMethod
]

{ #category : #accessing }
GtRrUnregisteredProcessCreator >> methodNode [
	^methodNode
]

{ #category : #accessing }
GtRrUnregisteredProcessCreator >> nodes [
	"Answer the message nodes of the method that create a process or a promise without registering it"
	^nodes
]

{ #category : #printing }
GtRrUnregisteredProcessCreator >> printOn: aStream [
	aStream print: (self method ifNil: [methodNode selector]).
	aStream << ': '.
	self selectors do: [:each | aStream << each] separatedBy: [aStream << ', ']
]

{ #category : #accessing }
GtRrUnregisteredProcessCreator >> selectors [
	"Answer the selectors of the offending sends, in the order of the source"
	^nodes collect: [:each | each selector]
]

{ #category : #initialization }
GtRrUnregisteredProcessCreator >> setMethodNode: aMethodNode nodes: aCollectionOfMessageNodes [
	methodNode := aMethodNode.
	nodes := aCollectionOfMessageNodes asArray
]
