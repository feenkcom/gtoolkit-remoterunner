Class {
	#name : #GtRrExplicitExampleTask,
	#superclass : #GtRrExamplesTask,
	#instVars : [
		'checkNames'
	],
	#category : #'RemoteRunner-Tests'
}

{ #category : #'instance creation' }
GtRrExplicitExampleTask class >> checkNames: aCollection [
	"aCollection is a collection of examples to run, in the form:
		ClassNameSymbol -> SelectorSymbol"

	^ self new checkNames: aCollection
]

{ #category : #'instance creation' }
GtRrExplicitExampleTask class >> exampleNames: aCollectionOfGtExample [
	"aCollection is a collection of examples to run, in the form:
		ClassNameSymbol -> SelectorSymbol"

	^ self new examples: aCollectionOfGtExample 
]

{ #category : #'instance creation' }
GtRrExplicitExampleTask class >> examples: aCollectionOfGtExample [
	"aCollection is a collection of examples to run, in the form:
		ClassNameSymbol -> SelectorSymbol"

	^ self new examples: aCollectionOfGtExample 
]

{ #category : #accessing }
GtRrExplicitExampleTask class >> leJsonV4Name [

	^ #gtRrExplicitExampleTask
]

{ #category : #visiting }
GtRrExplicitExampleTask >> acceptVisitor: aVisitor [

	^ aVisitor visitExplicitExampleTask: self
]

{ #category : #converting }
GtRrExplicitExampleTask >> asExplicitTask [
	"Answer the receiver as a list of explicit examples / tasks"

	^ self
]

{ #category : #accessing }
GtRrExplicitExampleTask >> checkNames [

	^ checkNames
]

{ #category : #accessing }
GtRrExplicitExampleTask >> checkNames: anObject [

	checkNames := anObject
]

{ #category : #accessing }
GtRrExplicitExampleTask >> examples [

	^ checkNames
]

{ #category : #accessing }
GtRrExplicitExampleTask >> examples: aCollection [
	"aCollection is a collection of examples to run, in the form:
		ClassNameSymbol -> SelectorSymbol"

	checkNames := aCollection asArray
]

{ #category : #'private - running' }
GtRrExplicitExampleTask >> group [

	^ GtExplicitExampleGroup new examples: (checkNames 
		collect: [ :each | | providerClass method |
			providerClass := self class environment classOrTraitNamed: each key asSymbol.
			method := providerClass lookupSelector: each value asSymbol.
			method ifNil: [ KeyNotFound
				signalFor: each value asSymbol
				in: providerClass ].
			(GtExampleFactory new
				createExampleForMethod: method
				withReceiverClass: providerClass) asExampleWithResult ]
		thenSelect: #isNotNil).
]

{ #category : #accessing }
GtRrExplicitExampleTask >> numberOfChecks [

	^ checkNames size
]

{ #category : #retrying }
GtRrExplicitExampleTask >> retryTaskForExampleNamed: aCheckName [
	^ self copy examples: {aCheckName}
]

{ #category : #accessing }
GtRrExplicitExampleTask >> splitTestsIn: aGtRrTaskContext [
	"Split examples into single-check retry tasks. A task-level error retries all named checks. When the task returns results, retry only failed and errored examples if enabled."

	self hasErrors ifFalse: [ ^ self splitFailingExamples ].
	checkNames size = 1 ifTrue: [ ^ {self copy} ].
	^ checkNames collect: [ :each | self retryTaskForExampleNamed: each ]
]
